import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

import 'preview_models.dart';

const _remoteBackground = Color(0xFF070B12);
const _remotePanel = Color(0xFF0F1624);
const _remotePanelHi = Color(0xFF141F33);
const _remoteBorder = Color(0xFF22304A);
const _remoteText = Color(0xFFE8EDF7);
const _remoteMuted = Color(0xFF8B99B2);
const _remoteAccent = Color(0xFF3B82F6);
const _remoteSound = Color(0xFFA855F7);

class PreviewRemoteHub extends StatefulWidget {
  const PreviewRemoteHub({
    super.key,
    required this.screens,
    required this.streams,
    required this.onClose,
    this.initialScreenLabel,
    this.soundManagerInitiallyOpen = false,
    this.title = '远程控制',
    this.subtitle,
    this.temporaryPreview = false,
    this.framed = true,
  });

  final List<PreviewScreen> screens;
  final List<PreviewAudioStream> streams;
  final VoidCallback onClose;
  final String? initialScreenLabel;
  final bool soundManagerInitiallyOpen;
  final String title;
  final String? subtitle;
  final bool temporaryPreview;
  final bool framed;

  @override
  State<PreviewRemoteHub> createState() => _PreviewRemoteHubState();
}

class _PreviewRemoteHubState extends State<PreviewRemoteHub> {
  String? _selectedScreen;
  bool _soundOpen = false;
  final Map<String, int> _volumes = {};

  @override
  void initState() {
    super.initState();
    _soundOpen = widget.soundManagerInitiallyOpen;
    for (final stream in widget.streams) {
      _volumes[stream.deviceId] = stream.volume;
    }
    _selectedScreen = _initialScreen();
  }

  @override
  void didUpdateWidget(covariant PreviewRemoteHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final stream in widget.streams) {
      _volumes.putIfAbsent(stream.deviceId, () => stream.volume);
    }
    if (_selectedScreen == null ||
        !widget.screens.any((screen) => screen.label == _selectedScreen)) {
      _selectedScreen = _initialScreen();
    }
  }

  String? _initialScreen() {
    final requested = widget.initialScreenLabel;
    if (requested != null &&
        widget.screens.any((screen) => screen.label == requested)) {
      return requested;
    }
    for (final screen in widget.screens) {
      if (screen.connected || screen.temporary) return screen.label;
    }
    return widget.screens.isEmpty ? null : widget.screens.first.label;
  }

  PreviewScreen? get _selected {
    for (final screen in widget.screens) {
      if (screen.label == _selectedScreen) return screen;
    }
    return null;
  }

  void _selectScreen(String label) {
    setState(() {
      _selectedScreen = label;
      _soundOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final viewable =
        selected != null && (selected.connected || selected.temporary);
    final content = viewable
        ? _RemoteDesktopMock(screen: selected)
        : const _NoScreenPlaceholder();

    if (!widget.framed) {
      return ColoredBox(
        color: _remoteBackground,
        child: SafeArea(
          child: Column(
            children: [
              _RemoteToolbar(
                screens: widget.screens,
                streams: widget.streams,
                selected: selected,
                soundOpen: _soundOpen,
                onScreenSelected: _selectScreen,
                onSoundToggle: () => setState(() => _soundOpen = !_soundOpen),
                onClose: widget.onClose,
                showBack: true,
                showWindowTitle: true,
                title: widget.title,
                temporaryPreview: widget.temporaryPreview,
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    content,
                    if (_soundOpen)
                      Positioned(
                        top: 12,
                        right: 14,
                        child: _SoundManagerPanel(
                          streams: widget.streams,
                          volumes: _volumes,
                          onVolumeChanged: (deviceId, value) {
                            setState(() => _volumes[deviceId] = value);
                          },
                          onClose: () => setState(() => _soundOpen = false),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: _remoteBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 40,
            spreadRadius: 2,
            offset: Offset(0, 18),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _RemoteWindowBar(
            title: widget.title,
            subtitle: widget.subtitle,
            onClose: widget.onClose,
          ),
          _RemoteToolbar(
            screens: widget.screens,
            streams: widget.streams,
            selected: selected,
            soundOpen: _soundOpen,
            onScreenSelected: _selectScreen,
            onSoundToggle: () => setState(() => _soundOpen = !_soundOpen),
            onClose: widget.onClose,
            showBack: false,
            showWindowTitle: false,
            title: widget.title,
            temporaryPreview: widget.temporaryPreview,
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                content,
                if (_soundOpen)
                  Positioned(
                    top: 12,
                    right: 14,
                    child: _SoundManagerPanel(
                      streams: widget.streams,
                      volumes: _volumes,
                      onVolumeChanged: (deviceId, value) {
                        setState(() => _volumes[deviceId] = value);
                      },
                      onClose: () => setState(() => _soundOpen = false),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoteWindowBar extends StatelessWidget {
  const _RemoteWindowBar({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF0B111C),
        border: Border(bottom: BorderSide(color: _remoteBorder)),
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/rustdesk_logo.png',
            width: 16,
            height: 16,
            filterQuality: FilterQuality.high,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: _remoteText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _remoteMuted, fontSize: 11),
              ),
            ),
          ] else
            const Spacer(),
          const _WindowChromeIcon(icon: Icons.remove_rounded),
          const _WindowChromeIcon(icon: Icons.crop_square_rounded),
          Tooltip(
            message: '关闭远程窗口',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onClose,
                child: const Padding(
                  padding: EdgeInsets.all(5),
                  child:
                      Icon(Icons.close_rounded, size: 17, color: _remoteMuted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowChromeIcon extends StatelessWidget {
  const _WindowChromeIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Icon(icon, size: 14, color: _remoteMuted.withOpacity(0.75)),
    );
  }
}

class _RemoteToolbar extends StatelessWidget {
  const _RemoteToolbar({
    required this.screens,
    required this.streams,
    required this.selected,
    required this.soundOpen,
    required this.onScreenSelected,
    required this.onSoundToggle,
    required this.onClose,
    required this.showBack,
    required this.showWindowTitle,
    required this.title,
    required this.temporaryPreview,
  });

  final List<PreviewScreen> screens;
  final List<PreviewAudioStream> streams;
  final PreviewScreen? selected;
  final bool soundOpen;
  final ValueChanged<String> onScreenSelected;
  final VoidCallback onSoundToggle;
  final VoidCallback onClose;
  final bool showBack;
  final bool showWindowTitle;
  final String title;
  final bool temporaryPreview;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      decoration: const BoxDecoration(
        color: _remotePanel,
        border: Border(bottom: BorderSide(color: _remoteBorder)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showTools = constraints.maxWidth >= 720;
          return Row(
            children: [
              if (showBack)
                _RemoteIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: '返回设备列表',
                  onTap: onClose,
                ),
              if (showWindowTitle)
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _remoteText,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              if (showTools) ...[
                const _RemoteIconButton(
                  icon: Icons.keyboard_rounded,
                  tooltip: '键盘',
                ),
                const _RemoteIconButton(
                  icon: Icons.content_paste_rounded,
                  tooltip: '剪贴板',
                ),
                const _RemoteIconButton(
                  icon: Icons.folder_open_rounded,
                  tooltip: '文件传输',
                ),
                const _RemoteIconButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  tooltip: '聊天',
                ),
              ],
              if (temporaryPreview) ...[
                const SizedBox(width: 4),
                const _PreviewChip(),
              ],
              const Spacer(),
              _ScreenSelector(
                screens: screens,
                selected: selected,
                onSelected: onScreenSelected,
              ),
              const SizedBox(width: 6),
              _SoundManagerButton(
                streamCount: streams.length,
                active: soundOpen,
                onTap: onSoundToggle,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RemoteIconButton extends StatelessWidget {
  const _RemoteIconButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Icon(
              icon,
              size: 18,
              color:
                  onTap == null ? _remoteMuted : _remoteText.withOpacity(0.9),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScreenSelector extends StatelessWidget {
  const _ScreenSelector({
    required this.screens,
    required this.selected,
    required this.onSelected,
  });

  final List<PreviewScreen> screens;
  final PreviewScreen? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final canSelect = screens.isNotEmpty;
    final label = selected?.label ?? '无屏幕';
    final connected =
        selected != null && (selected!.connected || selected!.temporary);
    return Theme(
      data: Theme.of(context).copyWith(
        popupMenuTheme: const PopupMenuThemeData(
          color: _remotePanelHi,
          textStyle: TextStyle(color: _remoteText, fontSize: 13),
        ),
      ),
      child: PopupMenuButton<String>(
        enabled: canSelect,
        tooltip: '选择屏幕',
        color: _remotePanelHi,
        onSelected: onSelected,
        itemBuilder: (context) => [
          for (final screen in screens)
            PopupMenuItem<String>(
              value: screen.label,
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: (screen.connected || screen.temporary)
                          ? _remoteAccent
                          : _remoteMuted.withOpacity(0.55),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    screen.label,
                    style: const TextStyle(
                      color: _remoteText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      screen.deviceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _remoteMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _remotePanelHi,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _remoteBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: connected
                      ? _remoteAccent
                      : _remoteMuted.withOpacity(0.55),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.monitor_rounded, size: 15, color: _remoteMuted),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: _remoteText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.expand_more_rounded,
                size: 18,
                color: canSelect ? _remoteMuted : _remoteMuted.withOpacity(0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoundManagerButton extends StatelessWidget {
  const _SoundManagerButton({
    required this.streamCount,
    required this.active,
    required this.onTap,
  });

  final int streamCount;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '声音管理',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 38,
            height: 34,
            decoration: BoxDecoration(
              color: active ? _remoteSound.withOpacity(0.18) : _remotePanelHi,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: active ? _remoteSound.withOpacity(0.55) : _remoteBorder,
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Center(
                  child: Icon(
                    Icons.volume_up_rounded,
                    size: 18,
                    color: _remoteText,
                  ),
                ),
                if (streamCount > 0)
                  Positioned(
                    right: -5,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: _remoteSound,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _remotePanel, width: 1.5),
                      ),
                      child: Text(
                        '$streamCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewChip extends StatelessWidget {
  const _PreviewChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF2A1B4C),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF6B46C1).withOpacity(0.65)),
      ),
      child: const Text(
        '临时预览',
        style: TextStyle(
          color: Color(0xFFD8C7FF),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SoundManagerPanel extends StatelessWidget {
  const _SoundManagerPanel({
    required this.streams,
    required this.volumes,
    required this.onVolumeChanged,
    required this.onClose,
  });

  final List<PreviewAudioStream> streams;
  final Map<String, int> volumes;
  final void Function(String deviceId, int value) onVolumeChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 318,
        constraints: const BoxConstraints(maxHeight: 390),
        decoration: BoxDecoration(
          color: _remotePanelHi,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _remoteBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x90000000),
              blurRadius: 24,
              spreadRadius: 1,
              offset: Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.volume_up_rounded,
                      size: 17, color: _remoteSound),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '声音管理',
                      style: TextStyle(
                        color: _remoteText,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: onClose,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded,
                          size: 16, color: _remoteMuted),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '分别调节各串流设备的输出音量',
                  style: TextStyle(color: _remoteMuted, fontSize: 10.5),
                ),
              ),
            ),
            if (streams.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 8, 14, 18),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '暂无声音串流',
                    style: TextStyle(color: _remoteMuted, fontSize: 12),
                  ),
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final stream in streams)
                        _SoundStreamRow(
                          stream: stream,
                          volume: volumes[stream.deviceId] ?? stream.volume,
                          onChanged: (value) =>
                              onVolumeChanged(stream.deviceId, value),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SoundStreamRow extends StatelessWidget {
  const _SoundStreamRow({
    required this.stream,
    required this.volume,
    required this.onChanged,
  });

  final PreviewAudioStream stream;
  final int volume;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.035),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _remoteSound.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  stream.deviceLetter,
                  style: const TextStyle(
                    color: Color(0xFFD8C7FF),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  stream.deviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _remoteText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$volume%',
                style: const TextStyle(
                  color: _remoteMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: _remoteSound,
              inactiveTrackColor: const Color(0xFF2C3852),
              thumbColor: const Color(0xFFD8C7FF),
              overlayColor: _remoteSound.withOpacity(0.16),
            ),
            child: Slider(
              value: volume.clamp(0, 100).toDouble(),
              min: 0,
              max: 100,
              onChanged: (value) => onChanged(value.round()),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoScreenPlaceholder extends StatelessWidget {
  const _NoScreenPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 150,
            height: 150,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.035),
            ),
            child: Image.asset(
              'assets/rustdesk_logo.png',
              width: 94,
              height: 94,
              filterQuality: FilterQuality.high,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            '当前暂无屏幕连接',
            style: TextStyle(
              color: _remoteMuted,
              fontSize: 12.5,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoteDesktopMock extends StatelessWidget {
  const _RemoteDesktopMock({required this.screen});

  final PreviewScreen screen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final windowWidth = math.min(constraints.maxWidth * 0.58, 640.0);
        final windowHeight = math.min(constraints.maxHeight * 0.62, 390.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: _wallpaperFor(screen),
              ),
            ),
            Positioned(
              left: -120,
              top: -160,
              child: _WallpaperOrb(
                size: 380,
                color: Colors.white.withOpacity(0.07),
              ),
            ),
            Positioned(
              right: -90,
              bottom: -130,
              child: _WallpaperOrb(
                size: 320,
                color: Colors.black.withOpacity(0.16),
              ),
            ),
            Positioned(
              top: 18,
              left: 18,
              child: _ScreenBadge(screen: screen),
            ),
            Center(
              child: SizedBox(
                width: windowWidth,
                height: windowHeight,
                child: _MockDesktopWindow(screen: screen),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              child: Center(child: _MockDock()),
            ),
          ],
        );
      },
    );
  }

  LinearGradient _wallpaperFor(PreviewScreen screen) {
    final label = screen.label;
    final palette = switch (screen.deviceLetter) {
      'A' => label.endsWith('2')
          ? const [Color(0xFF261046), Color(0xFF48216F), Color(0xFF1A173D)]
          : const [Color(0xFF0B315A), Color(0xFF165A98), Color(0xFF0A2241)],
      'B' => const [Color(0xFF3A2140), Color(0xFF9A476B), Color(0xFF2B1B38)],
      'C' => const [Color(0xFF0D2F35), Color(0xFF1D6660), Color(0xFF0D252B)],
      _ => const [Color(0xFF1A2544), Color(0xFF315AA0), Color(0xFF111A30)],
    };
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: palette,
    );
  }
}

class _WallpaperOrb extends StatelessWidget {
  const _WallpaperOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _ScreenBadge extends StatelessWidget {
  const _ScreenBadge({required this.screen});

  final PreviewScreen screen;

  @override
  Widget build(BuildContext context) {
    final icon = platformIconFor(screen.platform);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.33),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white.withOpacity(0.92)),
          const SizedBox(width: 7),
          Text(
            screen.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            screen.deviceName,
            style: TextStyle(
              color: Colors.white.withOpacity(0.76),
              fontSize: 10.5,
            ),
          ),
          if (screen.temporary) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF6B46C1).withOpacity(0.75),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '临时',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MockDesktopWindow extends StatelessWidget {
  const _MockDesktopWindow({required this.screen});

  final PreviewScreen screen;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xE60D1423),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x70000000),
            blurRadius: 34,
            spreadRadius: 2,
            offset: Offset(0, 16),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFF121C2F),
              border: Border(
                bottom: BorderSide(color: Color(0xFF1F2C45)),
              ),
            ),
            child: Row(
              children: [
                const _FakeTrafficLight(color: Color(0xFFFF5F57)),
                const SizedBox(width: 6),
                const _FakeTrafficLight(color: Color(0xFFFEBC2E)),
                const SizedBox(width: 6),
                const _FakeTrafficLight(color: Color(0xFF28C840)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'rustdevice — ${screen.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _remoteMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(Icons.search_rounded, size: 15, color: _remoteMuted),
                const SizedBox(width: 10),
                const Icon(Icons.more_horiz_rounded,
                    size: 15, color: _remoteMuted),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 136,
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B1220),
                    border: Border(
                      right: BorderSide(color: Color(0xFF1B273D)),
                    ),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _FakeSectionLabel('FILES'),
                      SizedBox(height: 9),
                      _FakeFileRow(
                        icon: Icons.folder_rounded,
                        text: 'project',
                        active: true,
                      ),
                      _FakeFileRow(
                        icon: Icons.description_outlined,
                        text: 'session.md',
                      ),
                      _FakeFileRow(
                        icon: Icons.description_outlined,
                        text: 'relay.json',
                      ),
                      _FakeFileRow(
                        icon: Icons.description_outlined,
                        text: 'screen.log',
                      ),
                      Spacer(),
                      Row(
                        children: [
                          Icon(Icons.sensors_rounded,
                              size: 12, color: _remoteAccent),
                          SizedBox(width: 6),
                          Text(
                            'session live',
                            style: TextStyle(
                              color: _remoteMuted,
                              fontSize: 9.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'rustdevice-agent',
                              style: TextStyle(
                                color: _remoteText,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E3A5F),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Text(
                                'LIVE',
                                style: TextStyle(
                                  color: Color(0xFF86C7FF),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const Spacer(),
                            const Icon(Icons.more_horiz_rounded,
                                size: 16, color: _remoteMuted),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const _FakeCodeLine(
                            width: 0.70, color: Color(0xFF5B7CFA)),
                        const _FakeCodeLine(
                            width: 0.48, color: Color(0xFF3BA8E8)),
                        const _FakeCodeLine(
                            width: 0.62, color: Color(0xFF7B5CE6)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A111F),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF1D2B43),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'session  screen=${screen.label}  relay=21122',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF8DB6E6),
                                  fontSize: 9.5,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              const SizedBox(height: 5),
                              const Text(
                                'status   connected  ·  12 ms',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFF8B99B2),
                                  fontSize: 9.5,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            const _FakePill('screen'),
                            const SizedBox(width: 6),
                            const _FakePill('audio'),
                            const SizedBox(width: 6),
                            const _FakePill('relay'),
                            const Spacer(),
                            Icon(
                              Icons.arrow_upward_rounded,
                              size: 14,
                              color: Colors.white.withOpacity(0.6),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FakeTrafficLight extends StatelessWidget {
  const _FakeTrafficLight({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _FakeSectionLabel extends StatelessWidget {
  const _FakeSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: _remoteMuted.withOpacity(0.7),
        fontSize: 8.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
      ),
    );
  }
}

class _FakeFileRow extends StatelessWidget {
  const _FakeFileRow({
    required this.icon,
    required this.text,
    this.active = false,
  });

  final IconData icon;
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF16243A) : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 13,
            color: active ? const Color(0xFF9CCBFF) : _remoteMuted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? _remoteText : _remoteMuted,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FakeCodeLine extends StatelessWidget {
  const _FakeCodeLine({required this.width, required this.color});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      height: 7,
      width: double.infinity,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: width,
        child: Container(
          height: 7,
          decoration: BoxDecoration(
            color: color.withOpacity(0.55),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}

class _FakePill extends StatelessWidget {
  const _FakePill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF17253D),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFF253858)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: _remoteMuted,
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MockDock extends StatelessWidget {
  const _MockDock();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.32),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DockIcon(icon: Icons.computer_rounded),
          SizedBox(width: 7),
          _DockIcon(icon: Icons.folder_rounded),
          SizedBox(width: 7),
          _DockIcon(icon: Icons.terminal_rounded),
          SizedBox(width: 7),
          _DockIcon(icon: Icons.chat_bubble_rounded),
          SizedBox(width: 7),
          _DockIcon(icon: Icons.settings_rounded),
        ],
      ),
    );
  }
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 15, color: Colors.white.withOpacity(0.92)),
    );
  }
}
