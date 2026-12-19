/// Data passed to the remote-control preview. The remote view is intentionally independent from
/// the final backend wiring: it only knows which screens and audio streams exist.
class PreviewScreen {
  const PreviewScreen({
    required this.label,
    required this.deviceId,
    required this.deviceLetter,
    required this.deviceName,
    required this.platform,
    required this.connected,
    this.temporary = false,
  });

  final String label;
  final String deviceId;
  final String deviceLetter;
  final String deviceName;
  final String platform;
  final bool connected;
  final bool temporary;
}

class PreviewAudioStream {
  const PreviewAudioStream({
    required this.deviceId,
    required this.deviceLetter,
    required this.deviceName,
    this.volume = 65,
  });

  final String deviceId;
  final String deviceLetter;
  final String deviceName;
  final int volume;
}
