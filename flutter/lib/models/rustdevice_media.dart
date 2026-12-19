/// RustDevice media modes.
///
/// The values are a bit set shared with the Rust core:
/// * bit 0: the remote desktop (screen),
/// * bit 1: the remote sound.
class RustDeviceMediaMode {
  RustDeviceMediaMode._();

  static const int screen = 1;
  static const int audio = 2;
  static const int both = 3;

  static bool hasScreen(int mode) => (mode & screen) != 0;
  static bool hasAudio(int mode) => (mode & audio) != 0;
  static bool isAudioOnly(int mode) => hasAudio(mode) && !hasScreen(mode);

  static String label(int mode) {
    if (isAudioOnly(mode)) return '声音';
    if (mode == screen) return '桌面';
    return '桌面 + 声音';
  }
}
