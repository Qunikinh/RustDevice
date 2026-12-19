import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'models.dart';

/// Platform glyphs for the bubble view.
///
/// The classic RustDesk peer cards draw the platform assets from `flutter/assets`
/// (`linux.svg`, `android.svg`, `win.svg`, `mac.svg`, ...). The bubble view previously used
/// Material icons with its own mapping (phone for every Android device, a generic computer for
/// Linux), which made the bubble list disagree with the other three device views. This widget
/// uses the same vector assets so all views share one platform-icon language. Android tablets
/// (including the Xiaomi Pad used for debugging) get a dedicated tablet glyph instead of the
/// phone glyph. Unknown platforms still fall back to the Material mapping.
class BubblePlatformGlyph extends StatelessWidget {
  const BubblePlatformGlyph({
    super.key,
    required this.platform,
    required this.size,
    required this.color,
  });

  final String platform;
  final double size;
  final Color color;

  static String? assetFor(String platform) {
    switch (platform.toLowerCase()) {
      case 'windows':
        return 'assets/win.svg';
      case 'linux':
        return 'assets/linux.svg';
      case 'mac os':
      case 'macos':
      case 'darwin':
        return 'assets/mac.svg';
      case 'android':
        return 'assets/android.svg';
      case 'androidtablet':
      case 'android_tablet':
      case 'tablet':
        return 'assets/tablet.svg';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final asset = assetFor(platform);
    final key = ValueKey('rustdevice-platform-icon-${platform.toLowerCase()}');
    if (asset != null) {
      return SvgPicture.asset(
        asset,
        package: 'rustdevice_bubble',
        key: key,
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );
    }
    return Icon(platformIconFor(platform), key: key, size: size, color: color);
  }
}
