import 'package:flutter/material.dart';

import 'models.dart';

/// The presentation of a sound-only login.
///
/// RustDesk normally waits for a first screen frame. In RustDevice's sound-only mode the Rust core
/// never requests one, so this panel replaces the empty remote canvas with a plain, theme-aware
/// message. It deliberately uses the ordinary RustDesk surface/text colours so the light and dark
/// themes keep their original black/white look. The normal remote toolbar stays available on top.
class RustDeviceAudioPanel extends StatelessWidget {
  const RustDeviceAudioPanel({
    super.key,
    required this.deviceId,
    this.deviceName = '',
    this.platform = '',
    this.onShowDesktop,
    this.volume,
    this.onVolumeChanged,
  });

  final String deviceId;
  final String deviceName;
  final String platform;

  /// Switch the live session from sound-only to screen + sound without reconnecting.
  final VoidCallback? onShowDesktop;

  /// Current per-session output volume in percent; when null the slider is omitted.
  final int? volume;

  /// Called with a 0..100 percentage while the user drags the volume slider.
  final ValueChanged<int>? onVolumeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final zh = Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
    final titleColor =
        theme.textTheme.titleLarge?.color ?? theme.colorScheme.onSurface;
    final name = deviceName.trim().isEmpty ? deviceId : deviceName.trim();
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      color: titleColor.withOpacity(0.66),
      height: 1.4,
    );
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: titleColor.withOpacity(0.52),
      height: 1.4,
    );

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 56, 32, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.graphic_eq_rounded,
                    size: 56,
                    color: titleColor.withOpacity(0.72),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    zh ? '仅声音传输' : 'Sound only',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    zh
                        ? '桌面画面没有在传输，声音正在实时播放。'
                        : 'The screen is not being sent. Sound is streaming live.',
                    textAlign: TextAlign.center,
                    style: bodyStyle,
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: theme.cardColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          platformIconFor(platform),
                          size: 17,
                          color: titleColor.withOpacity(0.72),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: titleColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          deviceId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: titleColor.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (volume != null) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 9, 10, 3),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.volume_up_rounded,
                                size: 17,
                                color: titleColor.withOpacity(0.72),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                zh ? '音量' : 'Volume',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: titleColor.withOpacity(0.72),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${volume!.clamp(0, 100)}%',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: titleColor.withOpacity(0.62),
                                ),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 12,
                              ),
                            ),
                            child: Slider(
                              value: volume!.clamp(0, 100).toDouble(),
                              min: 0,
                              max: 100,
                              onChanged: onVolumeChanged == null
                                  ? null
                                  : (value) => onVolumeChanged!(value.round()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (onShowDesktop != null) ...[
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: onShowDesktop,
                      icon: const Icon(Icons.desktop_windows_rounded, size: 18),
                      label: Text(zh ? '开启桌面' : 'Show desktop'),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    zh
                        ? '多台设备的声音可以同时播放。回到气泡列表，再拖一颗声音卫星即可加入另一路。'
                        : 'Sound from several devices can play together. Drop another sound satellite to add a channel.',
                    textAlign: TextAlign.center,
                    style: hintStyle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
