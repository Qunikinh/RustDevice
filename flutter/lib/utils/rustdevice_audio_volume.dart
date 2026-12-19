import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// Clamp and mirror a RustDevice session volume into the local FFI model.
///
/// The Rust core keeps the authoritative gain on the session's audio thread. This helper pushes a
/// 0..100 percentage to that handle and updates the notifier used by the sound UI. Each session has
/// its own handle, so adjusting one stream does not affect the others.
void applyRustDeviceAudioVolume(FFI ffi, int percent) {
  final clamped = percent.clamp(0, 100).toInt();
  bind.sessionRustdeviceSetAudioVolume(
    sessionId: ffi.sessionId,
    volume: clamped / 100.0,
  );
  ffi.rustDeviceAudioVolumePercent = clamped;
  ffi.rustDeviceAudioVolumeNotifier.value = clamped;
}
