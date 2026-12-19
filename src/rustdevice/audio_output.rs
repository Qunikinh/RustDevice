//! Local audio output routing for the Bluetooth hand-off.
//!
//! The actual pairing and radio link belong to the operating system. RustDevice only has to make
//! the next audio playback use the Bluetooth endpoint once the user accepted the hand-off. The
//! preferred output is read when an `AudioHandler` creates its output stream. Keeping this in a
//! tiny module makes the hand-off synchronous from the UI's point of view and does not require
//! restarting a running session.

use std::sync::{OnceLock, RwLock};

static PREFERRED_OUTPUT: OnceLock<RwLock<Option<String>>> = OnceLock::new();

fn preferred() -> &'static RwLock<Option<String>> {
    PREFERRED_OUTPUT.get_or_init(|| RwLock::new(None))
}

/// The output device name the next playback stream should use, if any.
pub fn preferred_audio_output() -> Option<String> {
    preferred()
        .read()
        .unwrap_or_else(|e| e.into_inner())
        .clone()
}

/// Route upcoming audio streams to `name`. `None` restores the system default output.
pub fn set_preferred_audio_output(name: Option<String>) {
    *preferred().write().unwrap_or_else(|e| e.into_inner()) = name
        .map(|name| name.trim().to_owned())
        .filter(|name| !name.is_empty());
}

/// Names of the output devices the current backend can address.
///
/// On Linux RustDesk plays through PulseAudio/PipeWire directly (`pactl`), on the other desktop
/// and mobile targets it uses cpal. Both share the same "output name" vocabulary:
/// * PulseAudio sinks (for example `bluez_output.…`), or
/// * cpal device names (for example `Headphones (Bluetooth Stereo)`).
///
/// The helper is intentionally best effort: an empty list means the platform has no local
/// enumerator and the user has to pick the Bluetooth endpoint in the system audio settings.
pub fn audio_output_devices() -> Vec<String> {
    #[cfg(target_os = "linux")]
    {
        linux_outputs()
    }
    #[cfg(not(target_os = "linux"))]
    {
        cpal_outputs()
    }
}

#[cfg(target_os = "linux")]
fn linux_outputs() -> Vec<String> {
    // `pactl` prints one sink per line with an index and a name. Bluetooth sinks contain
    // `bluez_output`; PipeWire's PulseAudio compatibility layer exposes the same names.
    let output = std::process::Command::new("pactl")
        .args(["list", "short", "sinks"])
        .output();
    let Ok(output) = output else {
        return Vec::new();
    };
    if !output.status.success() {
        return Vec::new();
    }
    String::from_utf8_lossy(&output.stdout)
        .lines()
        .filter_map(|line| line.split_whitespace().nth(1))
        .map(str::to_owned)
        .collect()
}

#[cfg(not(target_os = "linux"))]
fn cpal_outputs() -> Vec<String> {
    // Android and iOS build for one audio backend; cpal is the same backend RustDesk uses for
    // playback on Windows/macOS and the Android cpal fork. Keep the host call defensive so a
    // device enumeration failure never breaks the bubble view.
    use cpal::traits::{DeviceTrait, HostTrait};
    let host = cpal::default_host();
    let Ok(devices) = host.output_devices() else {
        return Vec::new();
    };
    devices.filter_map(|device| device.name().ok()).collect()
}

/// Heuristic used to offer a Bluetooth hand-off without needing a platform audio API. It matches
/// the names PulseAudio, PipeWire, WASAPI, CoreAudio and AAudio publish for Bluetooth endpoints.
pub fn is_bluetooth_output(name: &str) -> bool {
    let lowered = name.to_ascii_lowercase();
    [
        "bluez",
        "bluetooth",
        "a2dp",
        "airpods",
        "buds",
        "hands-free",
        "hands free",
    ]
    .iter()
    .any(|marker| lowered.contains(marker))
}
