//! Per-session playback volume for RustDevice's sound streams.
//!
//! RustDesk currently plays every remote sound session through its own audio thread. RustDevice
//! keeps that model (the operating system mixes the streams), but needs a small handle that the UI
//! can use to adjust one stream without touching the others. The handle is an atomic gain applied
//! to the decoded PCM samples inside the existing [`crate::client::AudioHandler`]. Keeping it in an
//! `Arc` means it survives format changes and reconnects of the session.

use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::Arc;

/// 1000 steps is enough for a 0–100% UI slider and avoids floating point conversion when storing.
const STEPS: u32 = 1000;

/// Handle for one session's playback gain.
#[derive(Clone, Debug)]
pub struct PlaybackVolume(Arc<AtomicU32>);

impl Default for PlaybackVolume {
    fn default() -> Self {
        Self(Arc::new(AtomicU32::new(STEPS)))
    }
}

impl PlaybackVolume {
    /// Create a default 100% gain handle.
    pub fn new() -> Self {
        Self::default()
    }

    /// Set the gain in the inclusive range 0.0..=1.0. Values outside the range are clamped.
    pub fn set(&self, volume: f32) {
        let value = if volume.is_finite() {
            (volume.clamp(0.0, 1.0) * STEPS as f32).round() as u32
        } else {
            STEPS
        };
        self.0.store(value, Ordering::Relaxed);
    }

    /// Return the current gain as 0.0..=1.0.
    pub fn get(&self) -> f32 {
        self.0.load(Ordering::Relaxed) as f32 / STEPS as f32
    }

    /// Multiply decoded samples in place. A gain of exactly 1.0 skips the loop so the ordinary
    /// RustDesk playback path remains untouched.
    #[inline]
    pub fn apply_in_place(&self, samples: &mut [f32]) {
        let volume = self.get();
        if volume != 1.0 {
            for sample in samples {
                *sample *= volume;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::PlaybackVolume;

    #[test]
    fn defaults_to_unity_gain() {
        let volume = PlaybackVolume::new();
        assert_eq!(volume.get(), 1.0);
        let mut samples = [0.25, -0.5];
        volume.apply_in_place(&mut samples);
        assert_eq!(samples, [0.25, -0.5]);
    }

    #[test]
    fn scales_independently_and_clamps() {
        let first = PlaybackVolume::new();
        let second = PlaybackVolume::new();
        first.set(0.5);
        second.set(0.0);
        let mut first_samples = [1.0, -0.5];
        let mut second_samples = [1.0, -0.5];
        first.apply_in_place(&mut first_samples);
        second.apply_in_place(&mut second_samples);
        assert_eq!(first.get(), 0.5);
        assert_eq!(first_samples, [0.5, -0.25]);
        assert_eq!(second.get(), 0.0);
        assert_eq!(second_samples, [0.0, -0.0]);
    }

    #[test]
    fn invalid_values_fall_back_to_full_volume() {
        let volume = PlaybackVolume::new();
        volume.set(f32::NAN);
        assert_eq!(volume.get(), 1.0);
        volume.set(4.0);
        assert_eq!(volume.get(), 1.0);
        volume.set(-2.0);
        assert_eq!(volume.get(), 0.0);
    }
}
