import 'package:flutter/material.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';
import 'package:flutter_hbb/utils/rustdevice_audio_volume.dart';
import 'package:get/get.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

/// Overlays the sound-only presentation on a remote session when its media mode has no screen.
///
/// Both the desktop and the mobile remote pages share this widget. It reads the mode from the
/// FFI model (mirrored from the Rust core) and only shows the panel in audio-only mode; "Show
/// desktop" is delegated to the page so it can update the live login without reconnecting.
class RustDeviceRemoteMediaOverlay extends StatelessWidget {
  const RustDeviceRemoteMediaOverlay({
    super.key,
    required this.ffi,
    required this.deviceId,
    required this.onShowDesktop,
  });

  final FFI ffi;
  final String deviceId;
  final VoidCallback onShowDesktop;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ffi.rustDeviceMediaModeNotifier,
      builder: (context, mode, _) {
        if (!RustDeviceMediaMode.isAudioOnly(mode)) {
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<int>(
          valueListenable: ffi.rustDeviceAudioVolumeNotifier,
          builder: (context, volumePercent, _) {
            return Obx(() {
              final pi = ffi.ffiModel.pi;
              // Reading isSet joins the GetX dependency so the device label updates when
              // PeerInfo arrives after the login.
              final ready = pi.isSet.value;
              return RustDeviceAudioPanel(
                deviceId: deviceId,
                deviceName: ready
                    ? (pi.hostname.isNotEmpty ? pi.hostname : pi.username)
                    : '',
                platform: ready ? pi.platform : '',
                volume: volumePercent,
                onVolumeChanged: (value) =>
                    applyRustDeviceAudioVolume(ffi, value),
                onShowDesktop: onShowDesktop,
              );
            });
          },
        );
      },
    );
  }
}
