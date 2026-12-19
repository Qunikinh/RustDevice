/// Pure helpers shared by the RustDevice 21122 agent client and its tests.
class RustDeviceAgentConfig {
  RustDeviceAgentConfig._();

  static const int modeScreen = 1;
  static const int modeAudio = 2;
  static const int modeBoth = 3;

  /// Build the `role` WebSocket URL for the hub. Query encoding is delegated to [Uri].
  static Uri? agentUri({
    required String hub,
    required String deviceId,
    required String deviceName,
    required String token,
    String role = 'client',
  }) {
    final base = Uri.tryParse(hub.trim());
    if (base == null || base.scheme.isEmpty || base.host.isEmpty) return null;
    if (deviceId.trim().isEmpty) return null;
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/ws/agent',
      queryParameters: {
        'device_id': deviceId.trim(),
        'role': role,
        'name': deviceName.trim(),
        if (token.trim().isNotEmpty) 'token': token.trim(),
      },
    );
  }

  /// Map the hub's mode string to the shared RustDevice media bits.
  static int modeFromName(dynamic value) {
    switch (value) {
      case 'screen':
        return modeScreen;
      case 'audio':
        return modeAudio;
      case 'both':
      default:
        return modeBoth;
    }
  }

  /// Format media bits as the mode string understood by the hub's control API.
  static String modeName(int mode) {
    if (mode == modeAudio) return 'audio';
    if (mode == modeScreen) return 'screen';
    return 'both';
  }

  /// Control API body for asking a target device to control a source device.
  static Map<String, dynamic> controlRequest({
    required String fromDevice,
    required String targetDevice,
    required String peerId,
    required int mode,
  }) {
    return {
      'fromDevice': fromDevice,
      'targetDevice': targetDevice,
      'peerId': peerId,
      'mode': modeName(mode),
    };
  }
}
