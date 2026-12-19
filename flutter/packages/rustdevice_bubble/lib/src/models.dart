import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Media channels a bubble can offer. The bit values are shared with the RustDevice core.
class BubbleMediaMode {
  BubbleMediaMode._();

  static const int screen = 1;
  static const int audio = 2;
  static const int both = 3;

  static bool hasScreen(int mode) => (mode & screen) != 0;
  static bool hasAudio(int mode) => (mode & audio) != 0;
  static bool isAudioOnly(int mode) => hasAudio(mode) && !hasScreen(mode);
  static int normalize(int mode) => (mode & both) == 0 ? both : mode & both;
}

/// A device as drawn on the bubble canvas. Kept free of RustDesk types so the widget is testable
/// in isolation and reusable on desktop and mobile.
@immutable
class BubbleDevice {
  const BubbleDevice({
    required this.id,
    required this.name,
    this.platform = '',
    this.online = true,
    this.isCurrent = false,
    this.isNearby = false,
    this.details = '',
    this.screenEnabled = true,
    this.audioEnabled = true,
    this.agentAvailable = false,
  });

  final String id;
  final String name;
  final String platform;
  final bool online;
  final bool isCurrent;
  final bool isNearby;

  /// Extra text for the tooltip (for example the numeric remote id).
  final String details;

  /// Whether this device currently offers its own screen / sound as a source.
  final bool screenEnabled;
  final bool audioEnabled;

  /// True when a DeepSeek Harness agent was found on this device.
  final bool agentAvailable;

  bool sourceEnabled(int mode) {
    if (mode == BubbleMediaMode.screen) return screenEnabled;
    if (mode == BubbleMediaMode.audio) return audioEnabled;
    return screenEnabled && audioEnabled;
  }

  BubbleDevice copyWith({
    String? id,
    String? name,
    String? platform,
    bool? online,
    bool? isCurrent,
    bool? isNearby,
    String? details,
    bool? screenEnabled,
    bool? audioEnabled,
    bool? agentAvailable,
  }) {
    return BubbleDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      platform: platform ?? this.platform,
      online: online ?? this.online,
      isCurrent: isCurrent ?? this.isCurrent,
      isNearby: isNearby ?? this.isNearby,
      details: details ?? this.details,
      screenEnabled: screenEnabled ?? this.screenEnabled,
      audioEnabled: audioEnabled ?? this.audioEnabled,
      agentAvailable: agentAvailable ?? this.agentAvailable,
    );
  }

  /// The seed RustDesk uses for the random colour annotation: id + platform.
  String get colorSeed => '$id$platform';

  bool get isRemote => !isCurrent;
}

/// Stable satellite angles per device. Kept on the lower/left/right arc (-15°..195°) so a button
/// never covers the name or the status badges above the main bubble.
List<double> satelliteAnglesFor(BubbleDevice device) {
  final random =
      math.Random(_stableStringHash('${device.colorSeed}:satellites'));
  const low = -15.0;
  const high = 195.0;
  final spread = 60.0 + random.nextDouble() * 80.0; // 60°..140° apart
  final base = low + random.nextDouble() * (high - low - spread);
  final first = base;
  final second = base + spread;
  if (random.nextBool()) {
    return [second, first];
  }
  return [first, second];
}

/// Places the agent bubble in the widest gap left by the two channel satellites.
double agentSatelliteAngleFor(BubbleDevice device, List<double> channelAngles) {
  if (channelAngles.length < 2) {
    return satelliteAnglesFor(device).first;
  }
  const low = -15.0;
  const high = 195.0;
  var a = channelAngles[0].clamp(low, high).toDouble();
  var b = channelAngles[1].clamp(low, high).toDouble();
  if (a > b) {
    final t = a;
    a = b;
    b = t;
  }
  final intervals = <List<double>>[
    [low, a],
    [a, b],
    [b, high],
  ];
  intervals.sort((x, y) => (y[1] - y[0]).compareTo(x[1] - x[0]));
  final best = intervals.first;
  return (best[0] + best[1]) / 2;
}

int _stableStringHash(String value) {
  var hash = 0x811C9DC5;
  for (final code in value.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash;
}

/// A live connection line between two bubbles.
@immutable
class BubbleLink {
  const BubbleLink({
    required this.fromId,
    required this.toId,
    required this.mode,
    this.bluetooth = false,
  });

  final String fromId;
  final String toId;
  final int mode;

  /// True when a single-channel sound link was handed over to a Bluetooth output.
  final bool bluetooth;

  BubbleLink copyWith({
    String? fromId,
    String? toId,
    int? mode,
    bool? bluetooth,
  }) {
    return BubbleLink(
      fromId: fromId ?? this.fromId,
      toId: toId ?? this.toId,
      mode: mode ?? this.mode,
      bluetooth: bluetooth ?? this.bluetooth,
    );
  }
}

/// The visual dimensions of one bubble.
@immutable
class BubbleVisualSpec {
  const BubbleVisualSpec({
    required this.mainRadius,
    required this.satelliteRadius,
    required this.satelliteDistance,
    required this.footprintRadius,
    required this.extent,
    required this.topInset,
    required this.sideInset,
    required this.bottomInset,
  });

  final double mainRadius;
  final double satelliteRadius;

  /// Distance from the main bubble centre to a satellite centre.
  final double satelliteDistance;

  /// Radius reserved per device in the packing layout, including its satellites.
  final double footprintRadius;

  /// Side of the square widget that holds the main bubble and its satellites.
  final double extent;

  final double topInset;
  final double sideInset;
  final double bottomInset;

  factory BubbleVisualSpec.forSize(Size size) {
    final shortest = math.min(size.width, size.height);
    final mainRadius = (shortest * 0.095).clamp(38.0, 60.0).toDouble();
    final satelliteRadius = mainRadius * 0.30;
    // Half of the satellite overlaps the big circle: its centre sits on the big circle's edge.
    final satelliteDistance = mainRadius;
    final footprintRadius = mainRadius + satelliteRadius + 5;
    return BubbleVisualSpec(
      mainRadius: mainRadius,
      satelliteRadius: satelliteRadius,
      satelliteDistance: satelliteDistance,
      footprintRadius: footprintRadius,
      extent: footprintRadius * 2,
      topInset: shortest < 430 ? 34 : 44,
      sideInset: 12,
      bottomInset: shortest < 430 ? 36 : 42,
    );
  }

  /// How many bubbles can be packed without their satellites touching.
  int capacityFor(Size size) {
    final width = size.width - 2 * footprintRadius - 2 * sideInset;
    final height = size.height - 2 * footprintRadius - topInset - bottomInset;
    if (width <= 0 || height <= 0) return 1;
    // Hexagonal packing cell area for a minimum centre distance of 2 * footprintRadius.
    final cellArea = 2 * math.sqrt(3) * footprintRadius * footprintRadius;
    return math.max(1, ((width * height) / cellArea * 0.86).floor());
  }
}

/// Platform glyph and human label for the device type.
IconData platformIconFor(String platform) {
  switch (platform.toLowerCase()) {
    case 'windows':
      return Icons.desktop_windows_rounded;
    case 'linux':
      return Icons.computer_rounded;
    case 'mac os':
    case 'macos':
    case 'darwin':
      return Icons.laptop_mac_rounded;
    case 'android':
      return Icons.phone_android_rounded;
    case 'androidtablet':
    case 'android_tablet':
    case 'tablet':
      return Icons.tablet_android_rounded;
    case 'ios':
      return Icons.phone_iphone_rounded;
    case 'web':
    case 'webdesktop':
      return Icons.language_rounded;
    default:
      return Icons.devices_other_rounded;
  }
}

String platformLabelFor(String platform) {
  switch (platform.toLowerCase()) {
    case 'windows':
      return 'Windows';
    case 'linux':
      return 'Linux';
    case 'mac os':
    case 'macos':
    case 'darwin':
      return 'macOS';
    case 'android':
    case 'androidtablet':
    case 'android_tablet':
    case 'tablet':
      return 'Android';
    case 'ios':
      return 'iOS';
    case 'web':
    case 'webdesktop':
      return 'Web';
    default:
      return platform.isEmpty ? 'Device' : platform;
  }
}

/// Palette for bubbles, satellites and links. Light mode uses soft pastels from the curated hue
/// set; dark mode switches every surface to deeper tones.
class BubblePalette {
  BubblePalette._();

  /// Unified light-grey edge for big bubbles, satellites and link outlines.
  static const Color edgeColor = Color(0xFFDDE3EB);

  /// Inline `<` arrow grey: slightly deeper than [edgeColor] to stay legible on pale links.
  static const Color linkArrowColor = Color(0xFFB8C3D1);

  static Color rustDeskSeedColor(String seed) {
    // RustDesk's device-card colour hash (common.dart: str2color).
    var hash = 160 << 16 + 114 << 8 + 91;
    for (var i = 0; i < seed.length; i += 1) {
      hash = seed.codeUnitAt(i) + ((hash << 5) - hash);
    }
    hash = hash % 16777216;
    return Color((hash & 0xFF7FFF) | (0xFF << 24));
  }

  /// Hues sampled from the reference palette: amber, brick, leaf, sky, deep blue, violet, magenta,
  /// rose, orange, aqua, olive and cream.
  static const List<double> _curatedHues = [
    44,
    0,
    118,
    199,
    214,
    265,
    321,
    337,
    17,
    171,
    82,
    38,
  ];

  static HSLColor _base(String seed, Brightness brightness) {
    final original = HSLColor.fromColor(rustDeskSeedColor(seed));
    var hue = _curatedHues.first;
    var bestDistance = 361.0;
    for (final candidate in _curatedHues) {
      final delta = ((candidate - original.hue + 540) % 360) - 180;
      final distance = delta.abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        hue = candidate;
      }
    }
    final dark = brightness == Brightness.dark;
    // Light: balanced pastel; dark: deeper, slightly desaturated tone.
    return HSLColor.fromAHSL(
      1,
      hue,
      dark ? 0.48 : 0.72,
      dark ? 0.42 : 0.84,
    );
  }

  static HSLColor _offline(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return HSLColor.fromAHSL(
      1,
      dark ? 220 : 215,
      dark ? 0.08 : 0.08,
      dark ? 0.40 : 0.87,
    );
  }

  static Color bubbleFill(
    String seed,
    Brightness brightness, {
    bool offline = false,
  }) {
    // Nearly opaque so moving links stay hidden below the bubble while the edge and glow read clearly.
    final base = offline ? _offline(brightness) : _base(seed, brightness);
    return base
        .withAlpha(
          brightness == Brightness.dark
              ? (offline ? 0.74 : 0.95)
              : (offline ? 0.90 : 0.97),
        )
        .toColor();
  }

  static Color bubbleBorder(
    String seed,
    Brightness brightness, {
    bool offline = false,
  }) {
    // The rim is the shared grey edge; offline devices use the same colour at lower opacity.
    return edgeColor.withOpacity(offline ? 0.80 : 0.96);
  }

  static Color bubbleGlow(
    String seed,
    Brightness brightness, {
    bool offline = false,
  }) {
    if (offline) return Colors.transparent;
    return _base(seed, brightness)
        .withSaturation(0.82)
        .withLightness(brightness == Brightness.dark ? 0.56 : 0.78)
        .withAlpha(brightness == Brightness.dark ? 0.32 : 0.26)
        .toColor();
  }

  static Color bubbleText(
    Brightness brightness, {
    bool offline = false,
  }) {
    if (offline) {
      return brightness == Brightness.dark
          ? const Color(0xFFB7C0CF)
          : const Color(0xFF64748B);
    }
    return brightness == Brightness.dark
        ? const Color(0xFFF7FAFF)
        : const Color(0xFF1C2A3E);
  }

  static Color offlineBorder(Brightness brightness) =>
      edgeColor.withOpacity(0.80);

  static Color get screenColor => const Color(0xFF3B82F6);
  static Color get audioColor => const Color(0xFFA855F7);

  /// Light mode uses coloured pastel channel tones; dark mode uses the deeper source tones.
  static Color screenColorFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF7FB7E7)
          : const Color(0xFFABD9FF);

  static Color audioColorFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFFB49FE8)
          : const Color(0xFFD8C7FF);

  static Color agentColorFor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF63C9BE)
          : const Color(0xFFB4EFE8);

  /// Satellite icons use a deep navy on the light pastel discs and white on the dark tones.
  static Color satelliteIconColor(Brightness brightness) =>
      brightness == Brightness.dark ? Colors.white : const Color(0xFF12305A);

  /// Two-entry colour list per link. Single channels return the same colour twice (solid stroke);
  /// only screen+sound uses two different colours for a blue-to-violet gradient.
  static List<Color> linkColors(int mode, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final screen = dark ? const Color(0xFF8FC1EC) : const Color(0xFFB8DDFB);
    final audio = dark ? const Color(0xFFB7A3EA) : const Color(0xFFE3D3FD);
    final normalized = BubbleMediaMode.normalize(mode);
    if (normalized == BubbleMediaMode.screen) return [screen, screen];
    if (normalized == BubbleMediaMode.audio) return [audio, audio];
    return [screen, audio];
  }
}

/// Canvas-local copy, kept independent of the RustDesk translation stack.
class BubbleCopy {
  const BubbleCopy._(this.chinese);

  final bool chinese;

  static BubbleCopy of(BuildContext context) {
    final language = Localizations.maybeLocaleOf(context)?.languageCode;
    return BubbleCopy._(language == 'zh');
  }

  String get currentBadge => chinese ? '本机' : 'THIS DEVICE';
  String get nearbyTooltip =>
      chinese ? '近距离设备，可切换蓝牙音频' : 'Nearby · Bluetooth audio ready';
  String get bluetoothTooltip =>
      chinese ? '声音正通过蓝牙播放' : 'Sound is playing over Bluetooth';
  String get online => chinese ? '在线' : 'Online';
  String get offline => chinese ? '离线' : 'Offline';
  String get dragToDevice =>
      chinese ? '拖到另一台设备以建立连接' : 'Drop onto another device to connect';
  String get invalidTarget =>
      chinese ? '无法连接到此设备' : 'Cannot connect to this device';
  String get dragConnecting => chinese ? '松手建立连接' : 'Release to connect';
  String get overflowPrefix => chinese ? '还有' : 'More devices';
  String get empty =>
      chinese ? '拖动气泡到另一台设备即可开始' : 'Drag a bubble onto another device to start';
  String get sourceDisabled => chinese
      ? '该设备的屏幕/声音源已关闭，单击小气泡重新开启'
      : 'This source is off. Tap its satellite to turn it back on.';
  String get alreadyConnected => chinese ? '已连接' : 'Already connected';
  String get connectFailed =>
      chinese ? '连接未完成' : 'Connection was not completed';

  String audioSources(int count) =>
      chinese ? '$count 路声音同时播放' : '$count sound sources playing together';

  String get connectedAudioSources => chinese ? '声音同时播放' : 'Sound sources';

  String satelliteTooltip(int mode) {
    final channel = mode == BubbleMediaMode.screen
        ? (chinese ? '屏幕' : 'screen')
        : (chinese ? '声音' : 'sound');
    return chinese
        ? '单击开关$channel · 拖动到设备连接$channel'
        : 'Tap to toggle $channel · drag onto a device to connect it';
  }

  String get agentTooltip =>
      chinese ? 'DeepSeek Harness · 点击打开' : 'DeepSeek Harness · click to open';

  String modeLabel(int mode) {
    switch (BubbleMediaMode.normalize(mode)) {
      case BubbleMediaMode.screen:
        return chinese ? '桌面' : 'Screen';
      case BubbleMediaMode.audio:
        return chinese ? '声音' : 'Sound';
      default:
        return chinese ? '桌面 + 声音' : 'Screen + Sound';
    }
  }
}
