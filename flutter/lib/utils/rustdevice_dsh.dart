import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/rustdevice_dsh_config.dart';
import 'package:http/http.dart' as http;

/// Discovers DSH-capable devices and builds relay URLs through the 21122 hub.
///
/// Configuration lives in [hubOption] and [tokenOption]; when the hub URL is empty it is derived
/// from the configured RustDesk ID/relay server host on port 21122.
class RustDeviceDsh extends ChangeNotifier {
  RustDeviceDsh._();

  static final RustDeviceDsh instance = RustDeviceDsh._();

  static const String hubOption = 'rustdevice-dsh-hub';
  static const String tokenOption = 'rustdevice-dsh-token';
  static const Duration _pollInterval = Duration(seconds: 15);
  static const Duration _requestTimeout = Duration(seconds: 8);

  bool _started = false;
  bool _refreshing = false;
  bool _refreshAgain = false;
  String _hub = '';
  String _token = '';
  Set<String> _devices = <String>{};

  String get hub => _hub;
  String get token => _token;

  bool hasDevice(String deviceId) => _devices.contains(deviceId);

  /// Begin polling the hub. Idempotent.
  void start() {
    if (_started || kIsWeb) return;
    _started = true;
    _loadConfig();
    unawaited(_refresh());
    Timer.periodic(_pollInterval, (_) {
      _loadConfig();
      unawaited(_refresh());
    });
  }

  Future<void> saveConfig({required String hub, required String token}) async {
    if (kIsWeb) return;
    try {
      await bind.mainSetLocalOption(key: hubOption, value: hub.trim());
      await bind.mainSetLocalOption(key: tokenOption, value: token.trim());
    } catch (error) {
      debugPrint('RustDeviceDsh: failed to save options: $error');
    }
    _loadConfig();
    await _refresh();
  }

  Uri? relayUri(String deviceId) => RustDeviceDshConfig.relayUri(
        hub: _hub,
        token: _token,
        deviceId: deviceId,
      );

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _loadConfig();
    if (_hub.isEmpty) {
      if (_devices.isNotEmpty) {
        _devices = <String>{};
        notifyListeners();
      }
      return;
    }
    _refreshing = true;
    try {
      final base = Uri.tryParse(_hub);
      if (base == null || base.host.isEmpty) return;
      final uri = base.replace(path: '/api/dsh');
      final headers = <String, String>{
        if (_token.isNotEmpty) 'authorization': 'Bearer $_token',
      };
      final response =
          await http.get(uri, headers: headers).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        debugPrint(
            'RustDeviceDsh: GET $uri returned HTTP ${response.statusCode}');
        return;
      }
      final decoded = jsonDecode(response.body);
      final ids = <String>{};
      if (decoded is Map && decoded['devices'] is List) {
        for (final item in decoded['devices'] as List) {
          if (item is! Map) continue;
          final id = (item['deviceId'] ?? '').toString().trim();
          if (id.isNotEmpty) ids.add(id);
        }
      }
      if (!setEquals(ids, _devices)) {
        _devices = ids;
        notifyListeners();
      }
    } catch (error) {
      debugPrint('RustDeviceDsh: refresh failed: $error');
    } finally {
      _refreshing = false;
      if (_refreshAgain) {
        _refreshAgain = false;
        unawaited(_refresh());
      }
    }
  }

  void _loadConfig() {
    final explicitHub = _readOption(hubOption);
    final token = _readOption(tokenOption);
    var hub = explicitHub;
    if (hub.isEmpty) {
      hub = RustDeviceDshConfig.hubFromServer(_readServerOption());
    }
    hub = RustDeviceDshConfig.normalizeHub(hub);
    if (hub != _hub || token != _token) {
      _hub = hub;
      _token = token;
      _devices = <String>{};
      notifyListeners();
    }
  }

  String _readOption(String key) {
    try {
      return bind.mainGetLocalOption(key: key).trim();
    } catch (_) {
      return '';
    }
  }

  String _readServerOption() {
    for (final key in const ['custom-rendezvous-server', 'relay-server']) {
      try {
        final value = bind.mainGetOptionSync(key: key).trim();
        if (value.isNotEmpty) return value;
      } catch (_) {
        // Server options are unavailable on some builds; try the next source.
      }
    }
    return '';
  }
}
