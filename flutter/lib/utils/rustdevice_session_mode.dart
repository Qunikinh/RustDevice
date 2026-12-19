import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';

/// Apply a media mode to a live login and update the local presentation state.
///
/// The Rust core updates its media registry and issues the capture/subscription changes. Here we
/// mirror the mode into the Flutter model so the sound-only panel can disappear as soon as the
/// user turns the screen back on, without opening a new connection.
void applyRustDeviceMediaMode(FFI ffi, int mode) {
  bind.sessionRustdeviceSetMediaMode(sessionId: ffi.sessionId, mode: mode);
  ffi.rustDeviceMediaMode = mode;
  ffi.rustDeviceMediaModeNotifier.value = mode;
  if (!RustDeviceMediaMode.hasScreen(mode)) {
    ffi.ffiModel.waitForFirstImage.value = false;
  }
}
