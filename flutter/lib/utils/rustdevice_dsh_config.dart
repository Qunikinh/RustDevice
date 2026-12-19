/// Pure helpers for the RustDevice DSH relay configuration.
///
/// Kept separate from [RustDeviceDsh] so the URL/derivation rules can be unit-tested without the
/// generated Rust bridge or Flutter platform bindings.
class RustDeviceDshConfig {
  RustDeviceDshConfig._();

  static const int defaultPort = 21122;

  /// Extracts a host from a server option value such as `id.example.com`, `id.example.com:21116`
  /// or `https://id.example.com:21116/`.
  static String hostOf(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    // Uri.tryParse accepts spaces in the authority and percent-encodes them; reject them here so
    // a pasted sentence or malformed option is not mistaken for a host.
    if (trimmed.contains(RegExp(r'\s'))) return '';
    var candidate = trimmed;
    if (!candidate.contains('://')) candidate = 'http://$candidate';
    final uri = Uri.tryParse(candidate);
    return uri?.host ?? '';
  }

  /// Derives the hub URL from a RustDesk ID/relay server value, always using the hub port.
  static String hubFromServer(String server) {
    final host = hostOf(server);
    if (host.isEmpty) return '';
    final urlHost = host.contains(':') ? '[$host]' : host;
    return 'http://$urlHost:$defaultPort';
  }

  /// Normalizes a configured hub URL; returns an empty string when it is not a usable URL.
  static String normalizeHub(String value) {
    var hub = value.trim();
    if (hub.isEmpty || hub.contains(RegExp(r'\s'))) return '';
    if (!hub.contains('://')) hub = 'http://$hub';
    final uri = Uri.tryParse(hub);
    if (uri == null || uri.host.isEmpty) return '';
    var normalized = uri.toString();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  /// Relay entry URL for one device. The hub token is carried as a query parameter so a browser
  /// can exchange it for the relay cookie on its first request.
  static Uri? relayUri({
    required String hub,
    required String token,
    required String deviceId,
  }) {
    final normalized = normalizeHub(hub);
    if (normalized.isEmpty || deviceId.trim().isEmpty) return null;
    final base = Uri.tryParse(normalized);
    if (base == null || base.host.isEmpty) return null;
    return base.replace(
      path: '/dsh/${Uri.encodeComponent(deviceId.trim())}/',
      queryParameters: token.trim().isEmpty ? null : {'token': token.trim()},
    );
  }
}
