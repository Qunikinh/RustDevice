//! RustDevice's smart-terminal coordination layer.
//!
//! RustDesk keeps the encrypted transport, authentication and relay protocol. RustDevice adds a
//! small client-side coordination layer on top:
//!
//! * every session can carry the screen, the sound, or both (`MediaMode`);
//! * the mode selected in the bubble view is handed to the session that the next login creates;
//! * audio sessions can opt into a specific output device so that a nearby sound stream can be
//!   handed over to a Bluetooth audio endpoint;
//! * multiple sound sessions are allowed to run side by side; each one owns its own audio output
//!   stream and the operating system mixes them, which is what makes a "sound hub" possible
//!   without re-encoding any remote audio.
//!
//! The module is deliberately transport agnostic: no rendezvous or relay message changes are
//! needed, so RustDevice clients keep working with RustDevice servers and the media choice remains
//! end-to-end.

use std::collections::HashMap;
use std::sync::{OnceLock, RwLock};
use std::time::{Duration, Instant};

mod audio_output;
mod audio_volume;

pub use audio_output::{
    audio_output_devices, is_bluetooth_output, preferred_audio_output, set_preferred_audio_output,
};
pub use audio_volume::PlaybackVolume;

/// How long a mode prepared in the bubble view may wait for its session to be created.
const PENDING_MODE_TTL: Duration = Duration::from_secs(120);

/// A media mode is a tiny bit set so that more channels can be added without changing the wire
/// format or the FFI signature: bit 0 is the screen, bit 1 is the sound.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MediaMode(u8);

impl MediaMode {
    pub const SCREEN: Self = Self(1);
    pub const AUDIO: Self = Self(2);
    pub const BOTH: Self = Self(3);

    pub const fn from_bits(bits: u8) -> Self {
        // An empty selection would produce a dead session, so it means "everything" where the
        // default path is used (for example when the UI could not offer a choice).
        let bits = bits & Self::BOTH.0;
        if bits == 0 {
            Self::BOTH
        } else {
            Self(bits)
        }
    }

    pub const fn bits(self) -> u8 {
        self.0
    }

    pub const fn screen_enabled(self) -> bool {
        self.0 & Self::SCREEN.0 != 0
    }

    pub const fn audio_enabled(self) -> bool {
        self.0 & Self::AUDIO.0 != 0
    }

    pub const fn is_audio_only(self) -> bool {
        self.audio_enabled() && !self.screen_enabled()
    }
}

impl Default for MediaMode {
    fn default() -> Self {
        Self::BOTH
    }
}

struct PendingMode {
    mode: MediaMode,
    at: Instant,
}

fn pending_modes() -> &'static RwLock<HashMap<String, PendingMode>> {
    static PENDING: OnceLock<RwLock<HashMap<String, PendingMode>>> = OnceLock::new();
    PENDING.get_or_init(|| RwLock::new(HashMap::new()))
}

fn prune_pending(map: &mut HashMap<String, PendingMode>, now: Instant) {
    map.retain(|_, pending| now.duration_since(pending.at) < PENDING_MODE_TTL);
}

/// Remember the media mode for the next login of `id`.
///
/// `connect()` calls this after normalizing the id (relay prefixes are stripped), so the key is
/// exactly the id `session_add` sees in the session window.
pub fn set_pending_mode(id: String, bits: u8) {
    let mode = MediaMode::from_bits(bits);
    let now = Instant::now();
    let mut map = pending_modes().write().unwrap_or_else(|e| e.into_inner());
    prune_pending(&mut map, now);
    map.insert(id, PendingMode { mode, at: now });
}

/// Consume the mode prepared for `id`.
///
/// A missing entry means the connection was not started from the bubble view; the compat
/// default is a normal RustDesk session (screen and sound).
pub fn take_pending_mode(id: &str) -> Option<MediaMode> {
    let now = Instant::now();
    let mut map = pending_modes().write().unwrap_or_else(|e| e.into_inner());
    prune_pending(&mut map, now);
    map.remove(id).map(|pending| pending.mode)
}

/// Drop a prepared mode, for example after the connection window was closed.
pub fn clear_pending_mode(id: &str) {
    pending_modes()
        .write()
        .unwrap_or_else(|e| e.into_inner())
        .remove(id);
}

fn session_modes() -> &'static RwLock<HashMap<u64, MediaMode>> {
    static MODES: OnceLock<RwLock<HashMap<u64, MediaMode>>> = OnceLock::new();
    MODES.get_or_init(|| RwLock::new(HashMap::new()))
}

/// Associate the mode with the login's own session id (not the UI window id).
pub fn register_session_mode(session_id: u64, mode: MediaMode) {
    session_modes()
        .write()
        .unwrap_or_else(|e| e.into_inner())
        .insert(session_id, mode);
}

pub fn session_media_mode(session_id: u64) -> MediaMode {
    session_modes()
        .read()
        .unwrap_or_else(|e| e.into_inner())
        .get(&session_id)
        .copied()
        .unwrap_or_default()
}

pub fn update_session_media_mode(session_id: u64, bits: u8) -> MediaMode {
    let mode = MediaMode::from_bits(bits);
    session_modes()
        .write()
        .unwrap_or_else(|e| e.into_inner())
        .insert(session_id, mode);
    mode
}

pub fn remove_session_media_mode(session_id: u64) {
    session_modes()
        .write()
        .unwrap_or_else(|e| e.into_inner())
        .remove(&session_id);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn modes_are_independent() {
        let screen = MediaMode::from_bits(MediaMode::SCREEN.bits());
        assert!(screen.screen_enabled());
        assert!(!screen.audio_enabled());
        let audio = MediaMode::from_bits(MediaMode::AUDIO.bits());
        assert!(audio.audio_enabled());
        assert!(!audio.screen_enabled());
        assert!(audio.is_audio_only());
        assert!(MediaMode::BOTH.screen_enabled() && MediaMode::BOTH.audio_enabled());
    }

    #[test]
    fn empty_selection_falls_back_to_both() {
        assert_eq!(MediaMode::from_bits(0), MediaMode::BOTH);
    }

    #[test]
    fn pending_mode_is_consumed_once() {
        set_pending_mode("rustdevice-test-peer".to_owned(), MediaMode::AUDIO.bits());
        assert_eq!(
            take_pending_mode("rustdevice-test-peer"),
            Some(MediaMode::from_bits(MediaMode::AUDIO.bits()))
        );
        assert_eq!(take_pending_mode("rustdevice-test-peer"), None);
    }
}
