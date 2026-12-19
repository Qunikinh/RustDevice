import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';
import 'package:flutter_hbb/mobile/widgets/rustdevice_dsh_sheet.dart';
import 'package:flutter_hbb/utils/rustdevice_agent.dart';
import 'package:flutter_hbb/utils/rustdevice_bluetooth_dialog.dart';
import 'package:flutter_hbb/utils/rustdevice_dsh.dart';
import 'package:flutter_hbb/utils/rustdevice_link_store.dart';
import 'package:flutter_hbb/utils/rustdevice_original_connection.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';
import 'package:url_launcher/url_launcher.dart';

import 'peer_card.dart';

/// Maps RustDesk peers to [BubbleDevice]s and turns gestures into connections or delegated control.
class RustDeviceBubbleTerminal extends StatefulWidget {
  const RustDeviceBubbleTerminal({
    super.key,
    required this.peers,
    this.onShowAll,
    this.peerTabIndex = PeerTabIndex.recent,
  });

  final List<Peer> peers;

  /// The peer tab this list was built from; the double-tap three-dot menu uses the matching
  /// classic-view menu variant.
  final PeerTabIndex peerTabIndex;

  /// Switch to the list view when there are more devices than the canvas can hold.
  final VoidCallback? onShowAll;

  @override
  State<RustDeviceBubbleTerminal> createState() =>
      _RustDeviceBubbleTerminalState();
}

class _RustDeviceBubbleTerminalState extends State<RustDeviceBubbleTerminal> {
  late final RustDeviceLinkStore _links;
  String _currentId = 'rustdevice-local';
  String _currentName = '';
  String _currentPlatform = '';
  bool _lanListenerAttached = false;
  Timer? _lanTimer;
  // Source choices belong to the app session, not a single peers-view subtree. Keeping them
  // static preserves the toggled state when the user switches between bubble and classic views.
  static final Map<String, int> _sourceModes = {};

  @override
  void initState() {
    super.initState();
    _links = RustDeviceLinkStore.instance..addListener(_onLinksChanged);
    _loadLocalDevice();
    RustDeviceDsh.instance.start();
    RustDeviceDsh.instance.addListener(_onDshChanged);
    RustDeviceAgent.instance.start();
    if (!kIsWeb) {
      try {
        gFFI.lanPeersModel.addListener(_onLanPeersChanged);
        _lanListenerAttached = true;
      } catch (_) {}
      _refreshLanDiscovery();
      _lanTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _refreshLanDiscovery(),
      );
    }
  }

  @override
  void dispose() {
    _lanTimer?.cancel();
    if (_lanListenerAttached) {
      try {
        gFFI.lanPeersModel.removeListener(_onLanPeersChanged);
      } catch (_) {}
    }
    _links.removeListener(_onLinksChanged);
    RustDeviceDsh.instance.removeListener(_onDshChanged);
    super.dispose();
  }

  void _loadLocalDevice() {
    try {
      final raw = bind.mainRustdeviceLocalInfo();
      final info = jsonDecode(raw);
      if (info is Map) {
        final id = (info['id'] ?? '').toString().trim();
        if (id.isNotEmpty) _currentId = id;
        final name = (info['name'] ?? '').toString().trim();
        if (name.isNotEmpty) _currentName = name;
        _currentPlatform = (info['platform'] ?? '').toString();
      }
    } catch (_) {}
    if (_currentPlatform.isEmpty) _currentPlatform = _platformName();
  }

  String _platformName() {
    if (kIsWeb) return 'Web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android';
      case TargetPlatform.iOS:
        return 'iOS';
      case TargetPlatform.linux:
        return 'Linux';
      case TargetPlatform.macOS:
        return 'Mac OS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.fuchsia:
        return 'Linux';
    }
  }

  int _sourceMode(String deviceId) =>
      _sourceModes[deviceId] ?? RustDeviceMediaMode.both;

  void _handleToggleSource(BubbleDevice device, int mode, bool enabled) {
    final old = _sourceMode(device.id);
    final next = enabled ? old | mode : old & ~mode;
    if (next == old) return;
    setState(() {
      _sourceModes[device.id] = next;
    });
    if (!enabled) {
      RustDeviceAgent.instance.removeDelegatedSourceChannel(device.id, mode);
    }
    if (enabled || device.isCurrent) return;
    // A disabled remote source must not remain in a delivered link.
    unawaited(() async {
      try {
        _links.removeSourceChannel(device.id, mode);
        await rustDeskWinManager.disableRustDeviceSource(device.id, mode);
      } catch (_) {
        // Source toggles still affect the local UI and future drags if a live window cannot
        // be reached; the next connection will use the new source state.
      }
    }());
  }

  void _refreshLanDiscovery() {
    if (kIsWeb) return;
    try {
      unawaited(bind.mainDiscover());
      unawaited(bind.mainLoadLanPeers());
    } catch (_) {}
  }

  void _onLanPeersChanged() {
    if (mounted) setState(() {});
  }

  void _onLinksChanged() {
    if (mounted) setState(() {});
  }

  void _onDshChanged() {
    if (mounted) setState(() {});
  }

  String _displayName(Peer peer) => rustDevicePeerName(peer);

  String _deviceType(Peer peer) {
    if (peer.platform.isEmpty) return 'Device';
    if (peer.platform.toLowerCase() == 'android' &&
        rustDeviceIsTabletHostname(peer.hostname, platform: peer.platform)) {
      return 'AndroidTablet';
    }
    return peer.platform;
  }

  @override
  Widget build(BuildContext context) {
    final nearIds = <String>{};
    if (!kIsWeb) {
      try {
        nearIds.addAll(gFFI.lanPeersModel.peers.map((peer) => peer.id));
      } catch (_) {}
    }

    final localLabel = _zh(context) ? '当前设备' : 'This device';
    final localDetails =
        _currentName.isEmpty ? _currentId : '$_currentName · $_currentId';
    // The debug tablet is an Android tablet, not a phone. Use the form factor for its glyph in
    // the same way the classic peer cards distinguish tablets from phones.
    final localIsTablet = isAndroid &&
        MediaQuery.maybeSizeOf(context)?.shortestSide != null &&
        MediaQuery.sizeOf(context).shortestSide >= 600;
    final localPlatform =
        localIsTablet && _currentPlatform.toLowerCase() == 'android'
            ? 'AndroidTablet'
            : _currentPlatform;
    final devices = <BubbleDevice>[
      BubbleDevice(
        id: _currentId,
        name: localLabel,
        platform: localPlatform,
        online: true,
        isCurrent: true,
        details: localDetails,
        screenEnabled:
            (_sourceMode(_currentId) & RustDeviceMediaMode.screen) != 0,
        audioEnabled:
            (_sourceMode(_currentId) & RustDeviceMediaMode.audio) != 0,
        agentAvailable: RustDeviceDsh.instance.hasDevice(_currentId),
      ),
    ];
    final seen = <String>{_currentId};
    for (final peer in widget.peers) {
      if (!seen.add(peer.id)) continue;
      devices.add(BubbleDevice(
        id: peer.id,
        name: _displayName(peer),
        platform: _deviceType(peer),
        online: peer.online,
        isNearby: peer.online && nearIds.contains(peer.id),
        details: rustDevicePeerDeviceName(peer),
        screenEnabled: (_sourceMode(peer.id) & RustDeviceMediaMode.screen) != 0,
        audioEnabled: (_sourceMode(peer.id) & RustDeviceMediaMode.audio) != 0,
        agentAvailable: RustDeviceDsh.instance.hasDevice(peer.id),
      ));
    }

    return AnimatedBuilder(
      animation: Listenable.merge([_links, RustDeviceAgent.instance]),
      builder: (context, _) => BubbleDevicesView(
        devices: devices,
        links: [..._links.links, ...RustDeviceAgent.instance.delegatedLinks],
        onConnect: _handleConnect,
        onShowAll: widget.onShowAll,
        onDeviceTap: _handleDeviceTap,
        onDeviceDoubleTap: _handleDeviceDoubleTap,
        onToggleSource: _handleToggleSource,
        onAgentTap: _handleAgentTap,
        onShutdown: _handleShutdown,
        onRestart: _handleRestart,
        // Current -> remote and remote -> remote are delegated via the 21122 hub: the target
        // device is asked to start the RustDesk connection itself. When no hub is configured,
        // only the original remote -> current control direction remains available.
        canConnect: (source, target) =>
            source.online &&
            target.online &&
            source.id != target.id &&
            (target.isCurrent || RustDeviceAgent.instance.canDelegate),
      ),
    );
  }

  Future<void> _handleDeviceDoubleTap(
    BubbleDevice device,
    Offset globalPosition,
  ) async {
    if (device.isCurrent || !mounted) return;
    Peer? peer;
    for (final item in widget.peers) {
      if (item.id == device.id) {
        peer = item;
        break;
      }
    }
    if (peer == null) return;
    await showRustDevicePeerMenu(
      context,
      peer,
      tab: widget.peerTabIndex,
      globalPosition: globalPosition,
    );
  }

  Future<void> _handleAgentTap(BubbleDevice device) async {
    final uri = RustDeviceDsh.instance.relayUri(device.id);
    if (uri == null) {
      _showMessage(_zh(context)
          ? '尚未配置 RustDevice DSH 中枢，请在设置中填写中枢地址。'
          : 'RustDevice DSH hub is not configured. Set it in Settings.');
      return;
    }
    if (!isDesktop && !kIsWeb) {
      // Phone/tablet: slide the DSH page down in-app; the top exit button returns.
      unawaited(RustDeviceDshSheet.open(
        context,
        deviceName: device.name,
        deviceId: device.id,
        uri: uri,
      ));
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _showMessage(_zh(context)
            ? '无法打开 DSH 页面，请检查默认浏览器。'
            : 'Could not open the DSH page in the default browser.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage(_zh(context)
            ? '无法打开 DSH 页面，请检查默认浏览器。'
            : 'Could not open the DSH page in the default browser.');
      }
    }
  }

  Future<void> _handleShutdown(BubbleDevice device) async {
    if (mounted) {
      _showMessage(_zh(context)
          ? '当前版本协议暂不支持远程关机，可使用重启或远端系统的电源管理。'
          : 'Remote shutdown is not supported by the current protocol yet. Use restart or the remote system power controls.');
    }
  }

  Future<void> _handleRestart(BubbleDevice device) async {
    if (device.isCurrent || !device.online) return;
    var sessions = 0;
    try {
      sessions = bind.peerGetSessionsCount(
        id: device.id,
        connType: ConnType.defaultConn.index,
      );
    } catch (_) {
      // Fall through to the window lookup; it reports whether a session accepted the request.
    }
    if (sessions == 0) {
      if (mounted) {
        _showMessage(_zh(context)
            ? '请先连接到该设备，再重启远端设备。'
            : 'Connect to the device before restarting it.');
      }
      return;
    }
    // The confirmation dialog lives in the remote window, which may still be hidden. Reveal the
    // session first so the user can see and confirm the restart.
    try {
      await rustDeskWinManager.showRemoteHub(peerId: device.id);
    } catch (_) {
      // The restart event still runs; if no window can be shown it simply finds no session.
    }
    final applied = await rustDeskWinManager.restartRustDeviceRemote(device.id);
    if (!mounted || applied) return;
    _showMessage(_zh(context)
        ? '无法重启远端设备：未找到可用的远控会话，或远端平台/权限不支持重启。'
        : 'Could not restart the remote device: no usable session, or the remote platform/permission does not allow it.');
  }

  void _handleDeviceTap(BubbleDevice device) {
    if (!isDesktop || kIsWeb) return;
    unawaited(_openRemoteUi(device));
  }

  Future<void> _openRemoteUi(BubbleDevice device) async {
    try {
      if (device.isCurrent) {
        await rustDeskWinManager.showRemoteHub();
        return;
      }
      if (!device.online) return;

      var sessions = 0;
      try {
        sessions = bind.peerGetSessionsCount(
          id: device.id,
          connType: ConnType.defaultConn.index,
        );
      } catch (_) {}
      final sourceMode = _sourceMode(device.id);
      if (sessions == 0 && sourceMode != 0) {
        // A click on another device opens its remote UI for management. It is intentionally not
        // written to RustDeviceLinkStore, so no connection line appears in the bubble list. It
        // uses only the device's enabled sources.
        await connect(
          context,
          device.id,
          rustDeviceMediaMode: sourceMode,
        );
      }
      if (!mounted) return;
      await rustDeskWinManager.showRemoteHub(peerId: device.id);
    } catch (_) {
      if (mounted) {
        _showMessage(_zh(context)
            ? '无法打开远控界面，请稍后重试'
            : 'Could not open the remote UI. Please try again.');
      }
    }
  }

  Future<void> _handleConnect(
    BubbleDevice source,
    BubbleDevice target,
    int mode,
  ) async {
    if (source.id == target.id) return;
    if (source.isCurrent && target.isCurrent) return;
    final normalized = BubbleMediaMode.normalize(mode);
    final requested = normalized & _sourceMode(source.id);
    if (requested == 0) {
      _showMessage(_zh(context)
          ? '该设备没有启用可用的屏幕或声音源'
          : 'This device has no enabled screen or sound source.');
      return;
    }
    if (!source.online || !target.online) return;

    if (target.isCurrent) {
      // The current device controls the source device through the normal RustDesk path.
      if (source.isCurrent) return;
      final remote = source;
      final local = target;
      if (local.id != _currentId) return;

      // Source toggles can remove one channel from an existing link. A later drag on the remote
      // should add the enabled channel back into that same session rather than starting a second
      // connection or being silently ignored.
      for (final link in _links.links) {
        if (link.fromId != remote.id || link.toId != local.id) continue;
        final available = _sourceMode(remote.id);
        final merged = link.mode | (normalized & available);
        if (merged == link.mode) return;
        _links.setMode(remote.id, merged);
        try {
          await rustDeskWinManager.setRustDeviceSourceMode(remote.id, merged);
        } catch (_) {
          // The link still records the requested channels; the next source change or reconnect
          // will apply them again.
        }
        return;
      }

      var bluetooth = false;
      if (!kIsWeb &&
          BubbleMediaMode.isAudioOnly(requested) &&
          remote.isNearby) {
        bluetooth = await _offerBluetooth(remote);
        if (!mounted) return;
      }

      _links.add(
        remoteId: remote.id,
        localId: local.id,
        mode: requested,
        bluetooth: bluetooth,
      );
      try {
        await connect(
          context,
          remote.id,
          rustDeviceMediaMode: requested,
        );
      } catch (_) {
        _links.remove(remote.id);
        if (mounted) {
          _showMessage(_zh(context)
              ? '无法开始连接，请稍后重试'
              : 'Could not start the connection. Please try again.');
        }
      }
      return;
    }

    // The target is another device: ask it to control the source. This covers remote A -> remote
    // B and current -> remote (share the current device outward). The current device only
    // orchestrates; the target device starts the actual RustDesk session.
    if (!RustDeviceAgent.instance.canDelegate) {
      _showMessage(_zh(context)
          ? '尚未配置 RustDevice 中枢，无法让其他设备代为控制。'
          : 'RustDevice hub is not configured; cannot delegate control.');
      return;
    }
    final targetName = target.name;
    final sourceName = source.name;
    final ok = await RustDeviceAgent.instance.requestControl(
      targetDevice: target.id,
      peerId: source.id,
      mode: requested,
    );
    if (!mounted) return;
    if (ok) {
      _showMessage(_zh(context)
          ? '已请求 $targetName 控制 $sourceName'
          : 'Asked $targetName to control $sourceName');
    } else {
      _showMessage(_zh(context)
          ? '无法发送控制请求，请检查中枢连接与令牌。'
          : 'Could not send the control request. Check the hub connection and token.');
    }
  }

  Future<bool> _offerBluetooth(BubbleDevice remote) async {
    if (!context.mounted) return false;
    return offerRustDeviceBluetooth(context, remoteName: remote.name);
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  bool _zh(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
}
