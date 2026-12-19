import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';
import 'package:flutter_hbb/utils/rustdevice_bluetooth_dialog.dart';
import 'package:flutter_hbb/utils/rustdevice_link_store.dart';

/// One remote device being dragged out of the classic grid/tile/list views.
///
/// The payload carries a closure that starts the normal RustDesk session. That keeps the actual
/// connection code in `connectInPeerTab` while this utility only coordinates the mode, the local
/// target, Bluetooth and link bookkeeping.
@immutable
class RustDevicePeerDrag {
  const RustDevicePeerDrag({
    required this.id,
    required this.name,
    required this.isCurrent,
    required this.mode,
    this.start,
  });

  final String id;
  final String name;
  final bool isCurrent;
  final int mode;

  /// Set for a remote source; null for the current device's channel buttons.
  final Future<void> Function(int mode)? start;
}

String rustDevicePeerName(Peer peer) {
  if (peer.alias.isNotEmpty) return peer.alias;
  if (peer.hostname.isNotEmpty) return peer.hostname;
  if (peer.username.isNotEmpty) return peer.username;
  return peer.id;
}

/// Shared coordinator for drag/tap connections made from the original grid/tile/list views.
///
/// The bubble view paints its own constellation and therefore tracks links in its own widget. The
/// original views intentionally do not paint lines, but still need the same local-device identity,
/// media-mode selection, Bluetooth request and session bookkeeping. They all use this process-wide
/// coordinator.
class RustDeviceOriginalConnection {
  RustDeviceOriginalConnection._() {
    _loadLocalDevice();
    _startLanDiscovery();
  }

  static final RustDeviceOriginalConnection instance =
      RustDeviceOriginalConnection._();

  final RustDeviceLinkStore links = RustDeviceLinkStore.instance;

  String _localId = '';
  String _localName = '';
  String _localPlatform = '';
  Timer? _lanTimer;

  String get localId => _localId;
  String get localName => _localName;
  String get localPlatform => _localPlatform;

  void _loadLocalDevice() {
    try {
      final raw = bind.mainRustdeviceLocalInfo();
      final info = jsonDecode(raw);
      if (info is Map) {
        _localId = (info['id'] ?? '').toString().trim();
        _localName = (info['name'] ?? '').toString().trim();
        _localPlatform = (info['platform'] ?? '').toString().trim();
      }
    } catch (_) {
      // Fall back to the platform below; the id is handled by the caller if unavailable.
    }
    if (_localPlatform.isEmpty) {
      if (kIsWeb) {
        _localPlatform = 'Web';
      } else {
        switch (defaultTargetPlatform) {
          case TargetPlatform.android:
            _localPlatform = 'Android';
            break;
          case TargetPlatform.iOS:
            _localPlatform = 'iOS';
            break;
          case TargetPlatform.linux:
            _localPlatform = 'Linux';
            break;
          case TargetPlatform.macOS:
            _localPlatform = 'Mac OS';
            break;
          case TargetPlatform.windows:
            _localPlatform = 'Windows';
            break;
          case TargetPlatform.fuchsia:
            _localPlatform = 'Linux';
            break;
        }
      }
    }
  }

  void _startLanDiscovery() {
    if (kIsWeb) return;
    _refreshLanDiscovery();
    _lanTimer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshLanDiscovery(),
    );
  }

  void _refreshLanDiscovery() {
    if (kIsWeb) return;
    try {
      unawaited(bind.mainDiscover());
      unawaited(bind.mainLoadLanPeers());
    } catch (_) {
      // Discovery is best effort; proximity only affects the optional Bluetooth prompt.
    }
  }

  bool isNearby(String peerId) {
    if (kIsWeb || peerId.isEmpty) return false;
    try {
      return gFFI.lanPeersModel.peers.any((peer) => peer.id == peerId);
    } catch (_) {
      return false;
    }
  }

  /// Start a session for [remoteId] with a single channel or both channels.
  ///
  /// [start] comes from the card that owns the session (or from the drag payload of the remote
  /// that was dragged). This keeps address-book/shared-password handling in `connectInPeerTab`.
  Future<void> connectRemote({
    required BuildContext context,
    required String remoteId,
    required String remoteName,
    required int mode,
    required Future<void> Function(int mode) start,
  }) async {
    final normalized = mode & RustDeviceMediaMode.both;
    final effectiveMode =
        normalized == 0 ? RustDeviceMediaMode.both : normalized;
    if (remoteId.isEmpty || remoteId == _localId) return;

    if (links.contains(remoteId) || _hasActiveSession(remoteId)) {
      _showMessage(
        context,
        _zh(context)
            ? '该设备已有连接。请先关闭现有会话，再连接需要的屏幕或声音。'
            : 'This device already has a session. Close it before starting another channel.',
      );
      return;
    }

    var useBluetooth = false;
    if (!kIsWeb &&
        RustDeviceMediaMode.isAudioOnly(effectiveMode) &&
        isNearby(remoteId)) {
      useBluetooth = await offerRustDeviceBluetooth(
        context,
        remoteName: remoteName,
      );
      if (!context.mounted) return;
    }

    links.add(
      remoteId: remoteId,
      localId: _localId,
      mode: effectiveMode,
      bluetooth: useBluetooth,
    );
    try {
      await start(effectiveMode);
    } catch (_) {
      links.remove(remoteId);
      if (context.mounted) {
        _showMessage(
          context,
          _zh(context)
              ? '无法开始连接，请稍后重试'
              : 'Could not start the connection. Please try again.',
        );
      }
    }
  }

  bool _hasActiveSession(String remoteId) {
    try {
      return bind.peerGetSessionsCount(
            id: remoteId,
            connType: ConnType.defaultConn.index,
          ) >
          0;
    } catch (_) {
      return false;
    }
  }

  void showDragToDeviceHint(BuildContext context) {
    _showMessage(
      context,
      _zh(context)
          ? '拖动到设备上的方形按钮，或点击设备上的按钮连接该通道。'
          : 'Drag onto a device, or tap a square channel button on a device.',
    );
  }

  void showOnlyLocalHint(BuildContext context) {
    _showMessage(
      context,
      _zh(context)
          ? '只能在本机与其他设备之间建立连接'
          : 'Connect this device with another device',
    );
  }

  void _showMessage(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  bool _zh(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
}
