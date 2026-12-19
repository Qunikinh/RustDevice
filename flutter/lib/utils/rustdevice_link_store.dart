import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

import 'rustdevice_bluetooth.dart';

class _StoredLink {
  _StoredLink({
    required this.remoteId,
    required this.localId,
    required this.mode,
    required this.bluetooth,
  }) : createdAt = DateTime.now();

  final String remoteId;
  final String localId;
  int mode;
  final bool bluetooth;
  final DateTime createdAt;

  /// A session may take a moment to show up after the connect window opens.
  bool seenSession = false;
  int misses = 0;
}

/// Keeps the constellation's connection lines alive across view switches.
///
/// A link is added when the user drops a bubble and removed once its RustDesk session disappears.
/// Session existence is checked with the same synchronous FFI RustDesk uses for tab counts; the
/// loop is intentionally cheap and only queries links that are currently drawn.
class RustDeviceLinkStore extends ChangeNotifier {
  RustDeviceLinkStore._() {
    // The periodic timer is owned by the event loop; the store is a process singleton.
    Timer.periodic(const Duration(seconds: 2), (_) => _tick());
  }

  static final RustDeviceLinkStore instance = RustDeviceLinkStore._();

  final Map<String, _StoredLink> _links = {};

  List<BubbleLink> get links => _links.values
      .map((link) => BubbleLink(
            fromId: link.remoteId,
            toId: link.localId,
            mode: link.mode,
            bluetooth: link.bluetooth,
          ))
      .toList(growable: false);

  bool contains(String remoteId) => _links.containsKey(remoteId);

  void add({
    required String remoteId,
    required String localId,
    required int mode,
    bool bluetooth = false,
  }) {
    if (remoteId.isEmpty || remoteId == localId) return;
    _links[remoteId] = _StoredLink(
      remoteId: remoteId,
      localId: localId,
      mode: BubbleMediaMode.normalize(mode),
      bluetooth: bluetooth,
    );
    notifyListeners();
  }

  /// Remove one source channel from a stored link. A link with no channels left is removed.
  /// The active RustDesk session is updated separately through the remote window.
  void setMode(String remoteId, int mode) {
    final link = _links[remoteId];
    if (link == null) return;
    final normalized = BubbleMediaMode.normalize(mode);
    if (normalized == link.mode) return;
    link.mode = normalized;
    notifyListeners();
  }

  void removeSourceChannel(String remoteId, int mode) {
    final link = _links[remoteId];
    if (link == null) return;
    final next = link.mode & ~mode;
    if (next == 0) {
      remove(remoteId);
      return;
    }
    final normalized = BubbleMediaMode.normalize(next);
    if (normalized == link.mode) return;
    link.mode = normalized;
    notifyListeners();
  }

  void remove(String remoteId) {
    final removed = _links.remove(remoteId);
    if (removed == null) return;
    _notifyBluetoothCleanup(hadBluetooth: removed.bluetooth);
    notifyListeners();
  }

  void _tick() {
    if (_links.isEmpty) return;
    var changed = false;
    final hadAnyBluetooth = _links.values.any((link) => link.bluetooth);
    for (final entry in _links.entries.toList(growable: false)) {
      final link = entry.value;
      int count;
      try {
        count = bind.peerGetSessionsCount(
          id: link.remoteId,
          connType: ConnType.defaultConn.index,
        );
      } catch (_) {
        // Do not drop a line because the core could not be queried.
        continue;
      }
      if (count > 0) {
        link.seenSession = true;
        link.misses = 0;
        continue;
      }
      final age = DateTime.now().difference(link.createdAt);
      if (link.seenSession) {
        link.misses += 1;
        if (link.misses >= 4) {
          _links.remove(entry.key);
          changed = true;
        }
      } else if (age > const Duration(seconds: 20)) {
        // The session never appeared (offline peer, cancelled login, ...).
        _links.remove(entry.key);
        changed = true;
      }
    }
    if (changed) {
      _notifyBluetoothCleanup(hadBluetooth: hadAnyBluetooth);
      notifyListeners();
    }
  }

  void _notifyBluetoothCleanup({required bool hadBluetooth}) {
    if (!hadBluetooth) return;
    final stillBluetooth = _links.values.any((link) => link.bluetooth);
    if (!stillBluetooth) {
      unawaited(RustDeviceBluetooth.clear());
    }
  }
}
