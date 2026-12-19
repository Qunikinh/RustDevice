import 'package:flutter_hbb/utils/rustdevice_agent_config.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

/// Coordinator-side delegated link state, kept pure so its transitions can be unit-tested.
class RustDeviceDelegatedLinks {
  final Map<String, BubbleLink> _links = {};
  final Map<String, String> _pendingRequests = {};
  final Set<String> _failedKeys = {};

  /// Request ids already in a terminal failed/unsupported/ended state; late `started` is ignored.
  final Set<String> _closedRequests = {};

  static String keyOf(String sourceId, String targetId) =>
      '$sourceId>$targetId';

  List<BubbleLink> get links => List<BubbleLink>.unmodifiable(_links.values);

  bool get isEmpty => _links.isEmpty;

  /// Handle an accepted control response, including a failure notification that raced ahead of it.
  bool noteControlAccepted({
    required String requestId,
    required String sourceId,
    required String targetId,
    required int mode,
  }) {
    final key = keyOf(sourceId, targetId);
    final requestIdTrimmed = requestId.trim();
    if (requestIdTrimmed.isNotEmpty) {
      if (_closedRequests.contains(requestIdTrimmed)) {
        // Consume the failure key so a later request for the same pair can draw its link.
        _failedKeys.remove(key);
        return false;
      }
      _pendingRequests[requestIdTrimmed] = key;
    }
    if (_failedKeys.remove(key)) return false;
    return _addLink(sourceId, targetId, mode);
  }

  /// Apply a hub `delegated_session` notification. Returns true when the drawn link set changed.
  bool handleHubNotification(Map<String, dynamic> message) {
    final requestId = (message['requestId'] ?? '').toString().trim();
    final status = (message['status'] ?? '').toString();
    final peerId = (message['peerId'] ?? '').toString().trim();
    final targetId = (message['targetDevice'] ?? '').toString().trim();
    final mappedKey = _pendingRequests[requestId];
    final key = mappedKey ??
        ((peerId.isNotEmpty && targetId.isNotEmpty)
            ? keyOf(peerId, targetId)
            : null);
    switch (status) {
      case 'started':
        var changed = false;
        if (requestId.isNotEmpty && _closedRequests.contains(requestId)) {
          return false;
        }
        if (key != null) {
          _failedKeys.remove(key);
          if (!_links.containsKey(key) &&
              peerId.isNotEmpty &&
              targetId.isNotEmpty) {
            changed = _addLink(
              peerId,
              targetId,
              RustDeviceAgentConfig.modeFromName(message['mode']),
            );
          }
          _pendingRequests[requestId] = key;
        }
        return changed;
      case 'failed':
      case 'unsupported':
      case 'ended':
        // A failure/end can race ahead of the HTTP response; suppress the later optimistic link.
        if (key != null && !_pendingRequests.containsKey(requestId)) {
          _failedKeys.add(key);
        }
        if (requestId.isNotEmpty) {
          _closedRequests.add(requestId);
        }
        _pendingRequests.remove(requestId);
        if (key != null && _links.remove(key) != null) {
          return true;
        }
        return false;
      default:
        return false;
    }
  }

  /// Rebuild links from `/api/delegated` after a coordinator reconnect.
  bool restoreFromSessions(Iterable<dynamic> sessions,
      {required String fromDevice}) {
    var changed = false;
    for (final item in sessions) {
      if (item is! Map) continue;
      if ((item['fromDevice'] ?? '').toString() != fromDevice) continue;
      final requestId = (item['requestId'] ?? '').toString().trim();
      if (requestId.isEmpty) continue;
      changed |= handleHubNotification({
        'type': 'delegated_session',
        'status': 'started',
        'requestId': requestId,
        'fromDevice': item['fromDevice'],
        'targetDevice': item['targetDevice'],
        'peerId': item['peerId'],
        'mode': item['mode'],
      });
    }
    return changed;
  }

  bool _addLink(String sourceId, String targetId, int mode) {
    final key = keyOf(sourceId, targetId);
    final normalized = BubbleMediaMode.normalize(mode);
    final existing = _links[key];
    _links[key] = existing == null
        ? BubbleLink(fromId: sourceId, toId: targetId, mode: normalized)
        : existing.copyWith(mode: existing.mode | normalized);
    return existing == null || existing.mode != _links[key]!.mode;
  }

  /// Remove one source channel; the link disappears when no channel remains.
  bool removeSourceChannel(String sourceId, int mode) {
    var changed = false;
    for (final entry in _links.entries.toList(growable: false)) {
      final link = entry.value;
      if (link.fromId != sourceId) continue;
      final next = link.mode & ~mode;
      if (next == 0) {
        _links.remove(entry.key);
        changed = true;
      } else if (next != link.mode) {
        _links[entry.key] = link.copyWith(mode: next);
        changed = true;
      }
    }
    return changed;
  }

  void clear() {
    _links.clear();
    _pendingRequests.clear();
    _failedKeys.clear();
    _closedRequests.clear();
  }
}
