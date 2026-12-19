import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_hbb/utils/rustdevice_agent_config.dart';
import 'package:flutter_hbb/utils/rustdevice_delegated_links.dart';
import 'package:flutter_hbb/utils/rustdevice_dsh.dart';
import 'package:flutter_hbb/utils/rustdevice_link_store.dart';
import 'package:http/http.dart' as http;
import 'package:rustdevice_bubble/rustdevice_bubble.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Client side of the 21122 hub: receives delegated control requests on a target device and asks
/// other devices to control a source (`POST /api/control`). Hub config is shared with
/// [RustDeviceDsh]; delegated links follow the hub's `started`/`ended` notifications.
class RustDeviceAgent extends ChangeNotifier {
  RustDeviceAgent._();

  static final RustDeviceAgent instance = RustDeviceAgent._();

  static const Duration _requestTimeout = Duration(seconds: 8);
  static const Duration _reconnectBase = Duration(seconds: 1);
  static const Duration _reconnectMax = Duration(seconds: 20);

  bool _started = false;
  bool _connecting = false;
  bool _connected = false;
  String _hub = '';
  String _token = '';
  String _deviceId = '';
  String _deviceName = '';
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _reconnectTimer;
  Duration _retryDelay = _reconnectBase;

  final RustDeviceDelegatedLinks _delegated = RustDeviceDelegatedLinks();
  final Map<String, _DelegatedTargetSession> _targetSessions = {};
  Timer? _targetWatchTimer;

  bool get canDelegate => _hub.isNotEmpty && _deviceId.isNotEmpty;
  List<BubbleLink> get delegatedLinks => _delegated.links;

  /// Begin listening for delegated control requests. Idempotent.
  void start() {
    if (_started || kIsWeb) return;
    _started = true;
    RustDeviceDsh.instance.start();
    _syncConfig();
    _loadIdentity();
    RustDeviceDsh.instance.addListener(_onHubMaybeChanged);
    _connect();
  }

  void _loadIdentity() {
    try {
      final raw = bind.mainRustdeviceLocalInfo();
      final info = jsonDecode(raw);
      if (info is Map) {
        _deviceId = (info['id'] ?? '').toString().trim();
        _deviceName = (info['name'] ?? '').toString().trim();
      }
    } catch (error) {
      debugPrint('RustDeviceAgent: failed to read local device info: $error');
    }
    if (_deviceId.isEmpty) _deviceId = 'rustdevice-local';
    if (_deviceName.isEmpty) _deviceName = _deviceId;
  }

  void _syncConfig() {
    _hub = RustDeviceDsh.instance.hub;
    _token = RustDeviceDsh.instance.token;
  }

  void _onHubMaybeChanged() {
    if (!_started) return;
    final beforeHub = _hub;
    final beforeToken = _token;
    _syncConfig();
    if (beforeHub == _hub && beforeToken == _token) return;
    _clearDelegatedLinks();
    _disconnect();
    _scheduleReconnect(immediate: true);
  }

  void _disconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    if (_connected) {
      _connected = false;
      notifyListeners();
    }
  }

  void _scheduleReconnect({bool immediate = false}) {
    if (!_started) return;
    _reconnectTimer?.cancel();
    final delay = immediate ? Duration.zero : _retryDelay;
    _retryDelay =
        _retryDelay * 2 > _reconnectMax ? _reconnectMax : _retryDelay * 2;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      unawaited(_connect());
    });
  }

  Uri? _agentUri() {
    if (_hub.isEmpty || _deviceId.isEmpty) return null;
    return RustDeviceAgentConfig.agentUri(
      hub: _hub,
      deviceId: _deviceId,
      deviceName: _deviceName,
      token: _token,
    );
  }

  Future<void> _connect() async {
    if (_connecting || !_started) return;
    final uri = _agentUri();
    if (uri == null) return;
    _connecting = true;
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 8));
      _subscription = channel.stream.listen(
        _onMessage,
        onDone: () => _onClosed(),
        onError: (Object error) {
          debugPrint('RustDeviceAgent: WebSocket error: $error');
          _onClosed();
        },
        cancelOnError: true,
      );
    } catch (error) {
      debugPrint('RustDeviceAgent: connect failed: $error');
      _channel = null;
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _onClosed() {
    _subscription = null;
    _channel = null;
    if (_connected) {
      _connected = false;
      notifyListeners();
    }
    debugPrint(
        'RustDeviceAgent: hub connection closed; reconnecting in ${_retryDelay.inMilliseconds}ms');
    _scheduleReconnect();
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> message;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      message = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    switch (message['type']) {
      case 'hello_ack':
        _retryDelay = _reconnectBase;
        if (!_connected) {
          _connected = true;
          notifyListeners();
        }
        debugPrint(
            'RustDeviceAgent: connected as ${message['deviceId']} role=${message['role']}');
        for (final session in _targetSessions.values.toList(growable: false)) {
          _send(_controlResult(session.request, status: 'started'));
        }
        unawaited(_restoreDelegatedSessions());
        break;
      case 'control_request':
        unawaited(_handleControlRequest(message));
        break;
      case 'delegated_session':
        _handleDelegatedSessionUpdate(message);
        break;
      default:
        break;
    }
  }

  bool _send(Map<String, dynamic> message) {
    final channel = _channel;
    if (channel == null || !_connected) return false;
    try {
      channel.sink.add(jsonEncode(message));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _restoreDelegatedSessions() async {
    if (!_connected || _hub.isEmpty || _deviceId.isEmpty) return;
    try {
      final base = Uri.tryParse(_hub);
      if (base == null || base.host.isEmpty) return;
      final uri = base.replace(
        path: '/api/delegated',
        queryParameters: {'fromDevice': _deviceId},
      );
      final headers = <String, String>{
        if (_token.isNotEmpty) 'authorization': 'Bearer $_token',
      };
      final response =
          await http.get(uri, headers: headers).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        debugPrint(
            'RustDeviceAgent: restore sessions failed HTTP ${response.statusCode}');
        return;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['sessions'] is! List) return;
      if (_delegated.restoreFromSessions(
        decoded['sessions'] as List,
        fromDevice: _deviceId,
      )) {
        debugPrint('RustDeviceAgent: restored delegated links from hub');
        notifyListeners();
      }
    } catch (error) {
      debugPrint('RustDeviceAgent: restore sessions failed: $error');
    }
  }

  Future<void> _handleControlRequest(Map<String, dynamic> message) async {
    final requestId = (message['requestId'] ?? '').toString();
    final peerId = (message['peerId'] ?? '').toString().trim();
    final mode = RustDeviceAgentConfig.modeFromName(message['mode']);
    if (requestId.isEmpty || peerId.isEmpty) {
      _send(_controlResult(message, status: 'failed', error: 'missing peerId'));
      return;
    }
    if (peerId == _deviceId) {
      _send(_controlResult(message,
          status: 'failed', error: 'cannot control itself'));
      return;
    }
    if (kIsWeb) {
      _send(_controlResult(message,
          status: 'unsupported',
          error: 'delegated control is unavailable on web'));
      return;
    }
    try {
      var sessions = 0;
      try {
        sessions = bind.peerGetSessionsCount(
          id: peerId,
          connType: ConnType.defaultConn.index,
        );
      } catch (_) {
        // If the count cannot be read, try to create the session.
      }
      if (isDesktop) {
        if (sessions == 0) {
          await bind.mainRustdeviceSetMediaMode(id: peerId, mode: mode);
          await rustDeskWinManager.newRemoteDesktop(peerId);
          // Reveal the new hidden remote window; retry while its tab is still booting.
          Future.delayed(const Duration(milliseconds: 700), () async {
            try {
              await rustDeskWinManager.showRemoteHub(peerId: peerId);
            } catch (_) {}
          });
          Future.delayed(const Duration(milliseconds: 1800), () async {
            try {
              await rustDeskWinManager.showRemoteHub(peerId: peerId);
            } catch (_) {}
          });
        } else {
          await rustDeskWinManager.showRemoteHub(peerId: peerId);
        }
      } else if (sessions == 0) {
        // Mobile target: push the usual RemotePage when the foreground navigator is available.
        final navigatorContext = globalKey.currentContext;
        if (navigatorContext == null) {
          _send(_controlResult(message,
              status: 'unsupported',
              error: 'target UI is not available to present the session'));
          return;
        }
        await bind.mainRustdeviceSetMediaMode(id: peerId, mode: mode);
        await connect(navigatorContext, peerId, rustDeviceMediaMode: mode);
      }
      // Mirror the session into the target's local link view; the session poll removes it at end.
      try {
        if (!RustDeviceLinkStore.instance.contains(peerId)) {
          RustDeviceLinkStore.instance.add(
            remoteId: peerId,
            localId: _deviceId,
            mode: mode,
          );
        }
      } catch (_) {
        // The link store may be inactive here; the remote window still presents the session.
      }
      _trackTargetSession(
        requestId,
        message,
        peerId,
        seen: sessions > 0,
      );
      _send(_controlResult(message, status: 'started', peerId: peerId));
    } catch (error) {
      debugPrint('RustDeviceAgent: failed to execute control request: $error');
      _send(_controlResult(message, status: 'failed', error: '$error'));
    }
  }

  Map<String, dynamic> _controlResult(
    Map<String, dynamic> request, {
    required String status,
    String? peerId,
    String? error,
  }) {
    return {
      'type': 'control_result',
      'requestId': request['requestId'] ?? '',
      'status': status,
      'fromDevice': request['fromDevice'] ?? '',
      'targetDevice': request['targetDevice'] ?? _deviceId,
      'peerId': peerId ?? request['peerId'] ?? '',
      'mode': request['mode'] ?? 'both',
      if (error != null) 'error': error,
    };
  }

  void _trackTargetSession(
    String requestId,
    Map<String, dynamic> request,
    String peerId, {
    required bool seen,
  }) {
    if (requestId.isEmpty) return;
    _targetSessions[requestId] = _DelegatedTargetSession(
      request: request,
      peerId: peerId,
      seen: seen,
    );
    _targetWatchTimer ??= Timer.periodic(
        const Duration(seconds: 2), (_) => _checkTargetSessions());
  }

  void _checkTargetSessions() {
    if (_targetSessions.isEmpty) {
      _targetWatchTimer?.cancel();
      _targetWatchTimer = null;
      return;
    }
    for (final entry in _targetSessions.entries.toList(growable: false)) {
      var count = 0;
      try {
        count = bind.peerGetSessionsCount(
          id: entry.value.peerId,
          connType: ConnType.defaultConn.index,
        );
      } catch (_) {
        continue;
      }
      if (count > 0) {
        entry.value.seen = true;
        continue;
      }
      final elapsed = DateTime.now().difference(entry.value.startedAt);
      if (entry.value.seen || elapsed > const Duration(seconds: 45)) {
        _targetSessions.remove(entry.key);
        _send(_controlResult(entry.value.request, status: 'ended'));
        debugPrint(
            'RustDeviceAgent: delegated session ${entry.key} for ${entry.value.peerId} ended');
      }
    }
    if (_targetSessions.isEmpty) {
      _targetWatchTimer?.cancel();
      _targetWatchTimer = null;
    }
  }

  /// Ask [targetDevice] to control [peerId]; returns whether the hub accepted the signal.
  Future<bool> requestControl({
    required String targetDevice,
    required String peerId,
    int mode = RustDeviceMediaMode.both,
  }) async {
    final targetId = targetDevice.trim();
    final sourceId = peerId.trim();
    if (targetId.isEmpty || sourceId.isEmpty || targetId == sourceId) {
      return false;
    }
    _syncConfig();
    if (_hub.isEmpty) return false;
    try {
      final base = Uri.tryParse(_hub);
      if (base == null || base.host.isEmpty) return false;
      final headers = <String, String>{
        'content-type': 'application/json',
        if (_token.isNotEmpty) 'authorization': 'Bearer $_token',
      };
      final response = await http
          .post(
            base.replace(path: '/api/control'),
            headers: headers,
            body: jsonEncode(RustDeviceAgentConfig.controlRequest(
              fromDevice: _deviceId,
              targetDevice: targetId,
              peerId: sourceId,
              mode: mode,
            )),
          )
          .timeout(_requestTimeout);
      if (response.statusCode != 200) {
        debugPrint(
            'RustDeviceAgent: control request failed HTTP ${response.statusCode}: ${response.body}');
        return false;
      }
      var requestId = '';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          requestId = (decoded['requestId'] ?? '').toString().trim();
        }
      } catch (_) {}
      final changed = _delegated.noteControlAccepted(
        requestId: requestId,
        sourceId: sourceId,
        targetId: targetId,
        mode: mode,
      );
      if (changed) notifyListeners();
      return true;
    } catch (error) {
      debugPrint('RustDeviceAgent: control request failed: $error');
      return false;
    }
  }

  void _handleDelegatedSessionUpdate(Map<String, dynamic> message) {
    debugPrint(
        'RustDeviceAgent: delegated_session ${message['requestId']} status=${message['status']}');
    if (_delegated.handleHubNotification(message)) {
      notifyListeners();
    }
  }

  /// Remove one source channel from delegated links.
  void removeDelegatedSourceChannel(String sourceId, int mode) {
    if (_delegated.removeSourceChannel(sourceId, mode)) {
      notifyListeners();
    }
  }

  void _clearDelegatedLinks() {
    final hadLinks = !_delegated.isEmpty;
    _delegated.clear();
    if (hadLinks) notifyListeners();
  }
}

class _DelegatedTargetSession {
  _DelegatedTargetSession({
    required this.request,
    required this.peerId,
    required this.seen,
  });

  final Map<String, dynamic> request;
  final String peerId;

  /// Becomes true once the local RustDesk session exists.
  bool seen;
  final DateTime startedAt = DateTime.now();
}
