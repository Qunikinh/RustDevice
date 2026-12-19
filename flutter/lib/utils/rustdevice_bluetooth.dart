import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// Result of asking the Rust core to select a Bluetooth audio endpoint.
class RustDeviceBluetoothResult {
  const RustDeviceBluetoothResult({
    required this.ok,
    this.device,
    this.outputs = const [],
  });

  final bool ok;
  final String? device;
  final List<String> outputs;

  static const empty = RustDeviceBluetoothResult(ok: false);
}

/// Cross-platform Bluetooth hand-off for sound-only sessions.
///
/// Android asks for the runtime Bluetooth permission through a small native channel. Windows and
/// Linux have no runtime permission model, so the Rust core selects a Bluetooth output endpoint
/// directly. The operating system owns pairing and the radio link; RustDevice only makes the next
/// audio playback use that endpoint, which is enough for the "nearby sound -> Bluetooth" flow.
class RustDeviceBluetooth {
  RustDeviceBluetooth._();

  static const MethodChannel _channel = MethodChannel('rustdevice/bluetooth');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Ask the user for Bluetooth permission. Returns true when the hand-off may proceed.
  static Future<bool> requestPermission() async {
    if (!_isAndroid) return true;
    try {
      final granted = await _channel.invokeMethod<bool>('requestBluetooth');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Open the system Bluetooth page so the user can connect an audio device.
  static Future<bool> openSettings() async {
    if (_isAndroid) {
      try {
        final opened =
            await _channel.invokeMethod<bool>('openBluetoothSettings');
        return opened ?? false;
      } catch (_) {
        return false;
      }
    }
    try {
      // Windows/Linux/macOS have no runtime permission dialog; open the standard settings
      // application instead so the user can connect the audio endpoint.
      return await bind.mainRustdeviceOpenBluetoothSettings();
    } catch (_) {
      return false;
    }
  }

  /// Select a Bluetooth audio endpoint for the next playback streams.
  ///
  /// Android routes media through the system's active A2DP device automatically, so there the
  /// hand-off only has to make sure such a device is connected. Desktop targets have no such
  /// implicit routing and use the Rust core to choose a named Bluetooth output endpoint.
  static Future<RustDeviceBluetoothResult> prepare() async {
    if (_isAndroid) {
      if (!await _androidA2dpConnected()) {
        return RustDeviceBluetoothResult.empty;
      }
      // cpal may not expose Android's Bluetooth endpoint by name. The A2DP check above already
      // confirmed the system route, so a missing named endpoint is not a failure here.
      final result = await _prepareRust();
      return result.ok ? result : const RustDeviceBluetoothResult(ok: true);
    }
    return _prepareRust();
  }

  static Future<RustDeviceBluetoothResult> _prepareRust() async {
    try {
      final raw = await bind.mainRustdevicePrepareBluetoothAudio();
      final data = jsonDecode(raw);
      if (data is! Map) return RustDeviceBluetoothResult.empty;
      final outputs = <String>[];
      for (final item in (data['outputs'] as List? ?? const [])) {
        outputs.add(item.toString());
      }
      final device = data['device']?.toString();
      return RustDeviceBluetoothResult(
        ok: data['ok'] == true,
        device: device == null || device.isEmpty ? null : device,
        outputs: outputs,
      );
    } catch (_) {
      return RustDeviceBluetoothResult.empty;
    }
  }

  static Future<bool> _androidA2dpConnected() async {
    try {
      final state =
          await _channel.invokeMethod<dynamic>('getBluetoothAudioState');
      if (state is Map) {
        return state['enabled'] == true && state['a2dpConnected'] == true;
      }
    } catch (_) {
      // Fall through to "not ready" so the user can connect an audio device and retry.
    }
    return false;
  }

  /// Route the next playback streams to a specific output name.
  static Future<bool> useOutput(String name) async {
    try {
      await bind.mainRustdeviceSetAudioOutput(name: name);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Restore the system default output once no Bluetooth sound link remains.
  static Future<void> clear() async {
    try {
      await bind.mainRustdeviceClearAudioOutput();
    } catch (_) {
      // The output preference is advisory; failure to clear must not break the device list.
    }
  }
}
