import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/remote_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';
import 'package:flutter_hbb/utils/rustdevice_audio_volume.dart';
import 'package:flutter_hbb/utils/rustdevice_session_mode.dart';
import 'package:get/get.dart';

/// Cross-session screen selector and sound manager for a RustDesk remote window.
///
/// RustDesk already supports one remote tab per connection. RustDevice turns that tab window into
/// the remote hub: tabs are grouped by peer, each peer gets a stable letter for this view (A, B,
/// ...), and its displays are labelled A1, A2, B1 and so on. The selected screen is shown in the
/// active tab; the sound menu lists every audio stream and lets each one be adjusted independently
/// through the Rust per-session gain.
///
/// The controls are intentionally in the tab bar rather than replacing the original remote
/// toolbar. Single-session users still keep the stock toolbar controls; the new cross-session
/// selectors sit beside them and are only useful once more than one remote tab is open.
class RustDeviceRemoteHubControls extends StatefulWidget {
  const RustDeviceRemoteHubControls({
    super.key,
    required this.tabController,
  });

  final DesktopTabController tabController;

  @override
  State<RustDeviceRemoteHubControls> createState() =>
      _RustDeviceRemoteHubControlsState();
}

class _RustDeviceRemoteHubControlsState
    extends State<RustDeviceRemoteHubControls> {
  final _screenMenu = MenuController();
  final _soundMenu = MenuController();

  DesktopTabController get _tabs => widget.tabController;

  FFI? _ffiForTab(TabInfo tab) {
    final page = tab.page;
    if (page is! RemotePage) return null;
    try {
      return page.ffi;
    } catch (_) {
      // The page state may not be mounted yet (for example while another tab is selected).
      // It will be picked up once that tab has been built once.
      return null;
    }
  }

  List<_RemoteGroup> _groups() {
    final tabs = _tabs.state.value.tabs;
    final groups = <String, _RemoteGroup>{};
    for (var i = 0; i < tabs.length; i += 1) {
      final tab = tabs[i];
      if (groups.containsKey(tab.key)) continue;
      final ffi = _ffiForTab(tab);
      if (ffi == null) continue;
      final pi = ffi.ffiModel.pi;
      final name = pi.hostname.isNotEmpty
          ? pi.hostname
          : (pi.username.isNotEmpty ? pi.username : tab.label);
      groups[tab.key] = _RemoteGroup(
        peerId: tab.key,
        tabIndex: i,
        ffi: ffi,
        letter: _letterFor(groups.length),
        name: name,
      );
    }
    return groups.values.toList(growable: false);
  }

  _RemoteGroup? _groupForPeer(String peerId) {
    for (final group in _groups()) {
      if (group.peerId == peerId) return group;
    }
    return null;
  }

  int _displayForGroup(_RemoteGroup group) {
    try {
      return CurrentDisplayState.find(group.peerId).value;
    } catch (_) {
      return group.pi.currentDisplay;
    }
  }

  String _screenLabel() {
    final tabs = _tabs.state.value.tabs;
    if (tabs.isEmpty) return translate('Screens');
    final selected =
        _tabs.state.value.selected.clamp(0, tabs.length - 1).toInt();
    final group = _groupForPeer(tabs[selected].key);
    if (group == null || !group.pi.isSet.value || group.pi.displays.isEmpty) {
      return translate('Screens');
    }
    final display = _displayForGroup(group);
    final letter = group.letter;
    if (display == kAllDisplayValue) return '$letter*';
    final count = group.pi.displays.length;
    if (display < 0 || display >= count) return letter;
    return '$letter${display + 1}';
  }

  void _selectScreen(_RemoteGroup group, int display) {
    final tabs = _tabs.state.value.tabs;
    final index = tabs.indexWhere((tab) => tab.key == group.peerId);
    if (index < 0) return;
    final pi = group.pi;
    if (!pi.isSet.value || display < 0 || display >= pi.displays.length) return;
    _tabs.jumpTo(index);
    if (!RustDeviceMediaMode.hasScreen(group.ffi.rustDeviceMediaMode)) {
      // A screen selection from the hub is also the way back from an audio-only session. Keep the
      // audio channel and bring the screen channel online before switching the display.
      applyRustDeviceMediaMode(group.ffi, RustDeviceMediaMode.both);
    }
    // Switching the display is safe on the group's existing FFI even before the tab page has
    // been built again. If the page was mounted already (the normal case) this updates at once.
    openMonitorInTheSameTab(
      display,
      group.ffi,
      pi,
      updateCursorPos: false,
    );
  }

  Widget _screenMenuContent(BuildContext context, MenuController controller) {
    return Obx(() {
      final groups = _groups();
      final rows = <Widget>[];
      for (final group in groups) {
        final pi = group.pi;
        // Joining isSet makes the menu refresh when peer information (including displays)
        // arrives after the tab was opened.
        if (!pi.isSet.value || pi.displays.isEmpty) continue;
        final display = _displayForGroup(group);
        final selectedTab = _tabs.state.value.selected == group.tabIndex;
        for (var i = 0; i < pi.displays.length; i += 1) {
          final active = selectedTab && display == i;
          rows.add(
            MenuItemButton(
              onPressed: () {
                controller.close();
                _selectScreen(group, i);
              },
              child: SizedBox(
                width: 236,
                child: Row(
                  children: [
                    Text(
                      '${group.letter}${i + 1}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        group.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (active) const Icon(Icons.check_rounded, size: 16),
                  ],
                ),
              ),
            ),
          );
        }
      }
      if (rows.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(translate('No screen')),
        );
      }
      return SizedBox(
        width: 260,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Text(
                    translate('Screens'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                ...rows,
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _soundMenuContent(BuildContext context, MenuController controller) {
    return Obx(() {
      final groups = _groups();
      final rows = <Widget>[];
      for (final group in groups) {
        if (!group.pi.isSet.value) continue;
        if (!RustDeviceMediaMode.hasAudio(group.ffi.rustDeviceMediaMode)) {
          continue;
        }
        if (group.ffi.ffiModel.permissions['audio'] == false) continue;
        rows.add(_SoundStreamRow(group: group));
      }
      if (rows.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(translate('No sound streams')),
        );
      }
      return SizedBox(
        width: 260,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Text(
                    translate('Sound manager'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                ...rows,
              ],
            ),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MenuAnchor(
          controller: _screenMenu,
          menuChildren: [
            Builder(
              builder: (context) => _screenMenuContent(context, _screenMenu),
            ),
          ],
          builder: (context, controller, _) {
            return Obx(
              () => _HubControlButton(
                tooltip: translate('Screens'),
                onTap: () =>
                    controller.isOpen ? controller.close() : controller.open(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.monitor_rounded,
                      size: 16,
                      color: MyTheme.tabbar(context).unSelectedIconColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _screenLabel(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: MyTheme.tabbar(context).unSelectedIconColor,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        MenuAnchor(
          controller: _soundMenu,
          menuChildren: [
            Builder(
              builder: (context) => _soundMenuContent(context, _soundMenu),
            ),
          ],
          builder: (context, controller, _) {
            return _HubControlButton(
              tooltip: translate('Sound manager'),
              onTap: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              child: Icon(
                Icons.volume_up_rounded,
                size: 18,
                color: MyTheme.tabbar(context).unSelectedIconColor,
              ),
            );
          },
        ),
      ],
    );
  }
}

class _RemoteGroup {
  const _RemoteGroup({
    required this.peerId,
    required this.tabIndex,
    required this.ffi,
    required this.letter,
    required this.name,
  });

  final String peerId;
  final int tabIndex;
  final FFI ffi;
  final String letter;
  final String name;

  PeerInfo get pi => ffi.ffiModel.pi;
}

class _SoundStreamRow extends StatelessWidget {
  const _SoundStreamRow({required this.group});

  final _RemoteGroup group;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: group.ffi.rustDeviceMediaModeNotifier,
      builder: (context, mode, _) {
        if (!RustDeviceMediaMode.hasAudio(mode)) {
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<int>(
          valueListenable: group.ffi.rustDeviceAudioVolumeNotifier,
          builder: (context, volume, _) {
            final clamped = volume.clamp(0, 100).toInt();
            return Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        group.letter,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text('$clamped%'),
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
                      value: clamped.toDouble(),
                      min: 0,
                      max: 100,
                      label: '$clamped%',
                      onChanged: (value) =>
                          applyRustDeviceAudioVolume(group.ffi, value.round()),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _HubControlButton extends StatelessWidget {
  const _HubControlButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(seconds: 1),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        hoverColor: MyTheme.tabbar(context).hoverColor,
        onTap: onTap,
        child: SizedBox(
          height: 28,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

String _letterFor(int index) {
  if (index < 0) return '?';
  if (index < 26) return String.fromCharCode(65 + index);
  return '${index + 1}';
}
