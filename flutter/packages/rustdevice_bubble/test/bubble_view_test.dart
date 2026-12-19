import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

const _local = BubbleDevice(
  id: '900',
  name: 'Workstation',
  platform: 'Windows',
  online: true,
  isCurrent: true,
);

const _remote = BubbleDevice(
  id: '100',
  name: 'Pixel',
  platform: 'Android',
  online: true,
  isNearby: true,
);

const _secondRemote = BubbleDevice(
  id: '101',
  name: 'Tablet',
  platform: 'Android',
  online: true,
);

const _agentRemote = BubbleDevice(
  id: '102',
  name: 'Agent host',
  platform: 'Linux',
  online: true,
  agentAvailable: true,
);

const _screenOffRemote = BubbleDevice(
  id: '103',
  name: 'Screen off',
  platform: 'Linux',
  online: true,
  screenEnabled: false,
);

const _offlineRemote = BubbleDevice(
  id: '104',
  name: 'Offline host',
  platform: 'Linux',
  online: false,
  agentAvailable: true,
);

Future<void> _pump(
  WidgetTester tester, {
  required List<BubbleDevice> devices,
  Future<void> Function(BubbleDevice, BubbleDevice, int)? onConnect,
  void Function(BubbleDevice, int, bool)? onToggleSource,
  ValueChanged<BubbleDevice>? onSelect,
  ValueChanged<BubbleDevice>? onDeviceTap,
  void Function(BubbleDevice, Offset)? onDeviceDoubleTap,
  ValueChanged<BubbleDevice>? onAgentTap,
  Future<void> Function(BubbleDevice)? onShutdown,
  Future<void> Function(BubbleDevice)? onRestart,
  bool Function(BubbleDevice, BubbleDevice)? canConnect,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: BubbleDevicesView(
          devices: devices,
          onConnect: onConnect ?? (_, __, ___) async {},
          onToggleSource: onToggleSource,
          onSelect: onSelect,
          onDeviceTap: onDeviceTap,
          onDeviceDoubleTap: onDeviceDoubleTap,
          onAgentTap: onAgentTap,
          onShutdown: onShutdown,
          onRestart: onRestart,
          canConnect: canConnect,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

/// Advances the physics simulation frame by frame so spring/drag motion plays out.
Future<void> _settle(WidgetTester tester, {double seconds = 7}) async {
  const step = Duration(milliseconds: 16);
  final frames = (seconds * 1000 / 16).round();
  for (var i = 0; i < frames; i += 1) {
    await tester.pump(step);
  }
}

void main() {
  testWidgets('shows the current device and its vector platform icon',
      (tester) async {
    await _pump(tester, devices: const [_local, _remote]);
    expect(find.text('Workstation'), findsOneWidget);
    expect(find.text('Pixel'), findsOneWidget);
    // Platform glyphs now use the same vector assets as the classic peer cards.
    expect(find.byKey(const ValueKey('rustdevice-platform-icon-windows')),
        findsWidgets);
    expect(find.byKey(const ValueKey('rustdevice-platform-icon-android')),
        findsWidgets);
    expect(find.text('本机'), findsNothing);
    expect(find.text('THIS DEVICE'), findsOneWidget);
  });

  testWidgets('dragging a big bubble connects both channels', (tester) async {
    final calls = <List<Object>>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onConnect: (source, target, mode) async {
        calls.add([source.id, target.id, mode]);
      },
    );
    final from =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    final to =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-900')));
    await tester.timedDragFrom(
      from,
      to - from,
      const Duration(milliseconds: 350),
    );
    expect(calls, [
      ['100', '900', BubbleMediaMode.both],
    ]);
    // The released bubble no longer snaps back to its original slot; it re-spaces around the
    // current device after a connection drop.
    await _settle(tester);
    final after =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    final currentAfter =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-900')));
    expect((after - currentAfter).distance, greaterThan(70));
  });

  testWidgets(
      'dragging a big bubble to empty space moves it without connecting',
      (tester) async {
    final calls = <List<Object>>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onConnect: (source, target, mode) async {
        calls.add([source.id, target.id, mode]);
      },
    );
    final from =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    final current =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-900')));
    // Move a little toward the current device, but stop well outside its drop radius. This lands
    // in empty canvas and should be treated as a free move, not a connection gesture.
    final target = Offset(current.dx + 240, current.dy);
    await tester.timedDragFrom(
      from,
      target - from,
      const Duration(milliseconds: 350),
    );
    // The bubble follows the pointer with a spring instead of teleporting, so at release it is
    // close to the drag destination rather than exactly on it.
    final atRelease =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    expect((atRelease - from).distance, greaterThan(10));
    expect(calls, isEmpty);
    // On release it keeps its new side: a bubble dragged from left to right stays on the right
    // instead of returning to its original slot, while the constellation stays evenly spaced.
    await _settle(tester, seconds: 8);
    final settled =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    final currentAfter =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-900')));
    expect(settled.dx, greaterThan(currentAfter.dx + 40));
    expect((settled - from).distance, greaterThan(80));
    expect((settled - currentAfter).distance, greaterThan(70));
    expect(find.textContaining('拖动气泡建立连接'), findsNothing);
  });

  testWidgets(
      'offline bubbles grey out without a slash; manual source close keeps the slash',
      (tester) async {
    await _pump(
      tester,
      devices: const [_local, _offlineRemote, _screenOffRemote],
    );
    // Offline device: satellites are grey and must not show the slash marker.
    for (final mode in [BubbleMediaMode.screen, BubbleMediaMode.audio]) {
      expect(
        find.byKey(ValueKey('rustdevice-bubble-104-sat-$mode')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('rustdevice-bubble-104-slash-$mode')),
        findsNothing,
      );
    }
    // Offline agent small bubble also has no slash.
    expect(find.byKey(const ValueKey('rustdevice-bubble-104-agent')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('rustdevice-bubble-104-slash-4')),
        findsNothing);
    // Online device whose screen source was manually closed keeps the slash on that channel.
    expect(
      find.byKey(
          ValueKey('rustdevice-bubble-103-slash-${BubbleMediaMode.screen}')),
      findsOneWidget,
    );
    expect(
      find.byKey(
          ValueKey('rustdevice-bubble-103-slash-${BubbleMediaMode.audio}')),
      findsNothing,
    );
  });

  testWidgets('agent uses the new sparkle icon instead of the old robot',
      (tester) async {
    await _pump(tester, devices: const [_local, _agentRemote]);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
    expect(find.byIcon(Icons.smart_toy_rounded), findsNothing);
  });

  testWidgets('tablet and Linux bubbles use shared vector platform glyphs',
      (tester) async {
    const tablet = BubbleDevice(
      id: '105',
      name: 'Xiaomi Pad',
      platform: 'AndroidTablet',
      online: true,
    );
    const linux = BubbleDevice(
      id: '106',
      name: 'ubuntu2610',
      platform: 'Linux',
      online: true,
    );
    await _pump(tester, devices: const [_local, tablet, linux]);
    expect(find.byKey(const ValueKey('rustdevice-platform-icon-androidtablet')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('rustdevice-platform-icon-linux')),
        findsOneWidget);
  });

  testWidgets(
      'double tapping a remote bubble invokes the classic menu callback',
      (tester) async {
    final taps = <String>[];
    final positions = <Offset>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onDeviceDoubleTap: (device, globalPosition) {
        taps.add(device.id);
        positions.add(globalPosition);
      },
    );
    final center =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));
    expect(taps, ['100']);
    expect(positions.single, isNot(Offset.zero));
  });

  testWidgets('dragging the sound satellite connects sound only',
      (tester) async {
    final calls = <List<Object>>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onConnect: (source, target, mode) async {
        calls.add([source.id, target.id, mode]);
      },
    );
    final from = tester.getCenter(
      find.byKey(const ValueKey('rustdevice-bubble-100-sat-2')),
    );
    final to = tester.getCenter(
      find.byKey(const ValueKey('rustdevice-bubble-900')),
    );
    await tester.timedDragFrom(
      from,
      to - from,
      const Duration(milliseconds: 350),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(calls, [
      ['100', '900', BubbleMediaMode.audio],
    ]);
  });

  testWidgets('dragging one remote bubble onto another connects them',
      (tester) async {
    final calls = <List<Object>>[];
    await _pump(
      tester,
      devices: const [_local, _remote, _secondRemote],
      onConnect: (source, target, mode) async {
        calls.add([source.id, target.id, mode]);
      },
    );
    final from =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-100')));
    final to =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-101')));
    await tester.timedDragFrom(
      from,
      to - from,
      const Duration(milliseconds: 350),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(calls, [
      ['100', '101', BubbleMediaMode.both],
    ]);
  });

  testWidgets('tapping a satellite toggles that source instead of connecting',
      (tester) async {
    final connects = <List<Object>>[];
    final toggles = <List<Object>>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onConnect: (source, target, mode) async {
        connects.add([source.id, target.id, mode]);
      },
      onToggleSource: (device, mode, enabled) {
        toggles.add([device.id, mode, enabled]);
      },
    );
    await tester.tap(
      find.byKey(const ValueKey('rustdevice-bubble-100-sat-2')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(connects, isEmpty);
    expect(toggles, [
      ['100', BubbleMediaMode.audio, false],
    ]);
  });

  testWidgets('a disabled satellite cannot be dragged to connect',
      (tester) async {
    final calls = <List<Object>>[];
    await _pump(
      tester,
      devices: const [_local, _screenOffRemote],
      onConnect: (source, target, mode) async {
        calls.add([source.id, target.id, mode]);
      },
    );
    final from = tester.getCenter(
      find.byKey(const ValueKey('rustdevice-bubble-103-sat-1')),
    );
    final to =
        tester.getCenter(find.byKey(const ValueKey('rustdevice-bubble-900')));
    await tester.timedDragFrom(
      from,
      to - from,
      const Duration(milliseconds: 350),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(calls, isEmpty);
  });

  testWidgets('clicking a bubble invokes the device tap action',
      (tester) async {
    final taps = <String>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onDeviceTap: (device) => taps.add(device.id),
    );
    await tester.tap(find.byKey(const ValueKey('rustdevice-bubble-900')));
    await tester.tap(find.byKey(const ValueKey('rustdevice-bubble-100')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(taps, ['900', '100']);
  });

  testWidgets(
      'clicking a remote bubble keeps selection while invoking device tap',
      (tester) async {
    final taps = <String>[];
    final selections = <String>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onSelect: (device) => selections.add(device.id),
      onDeviceTap: (device) => taps.add(device.id),
    );
    await tester.tap(find.byKey(const ValueKey('rustdevice-bubble-100')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(taps, ['100']);
    expect(selections, ['100']);
  });

  testWidgets('clicking the agent bubble invokes the harness action',
      (tester) async {
    final taps = <String>[];
    await _pump(
      tester,
      devices: const [_local, _agentRemote],
      onAgentTap: (device) => taps.add(device.id),
    );
    await tester.tap(
      find.byKey(const ValueKey('rustdevice-bubble-102-agent')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(taps, ['102']);
  });

  testWidgets('long pressing with only restart shows only the restart action',
      (tester) async {
    final actions = <String>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onRestart: (device) async => actions.add('restart:${device.id}'),
    );
    await tester.longPress(find.byKey(const ValueKey('rustdevice-bubble-100')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.power_settings_new_rounded), findsNothing);
    expect(find.byIcon(Icons.restart_alt_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.restart_alt_rounded));
    await tester.pump(const Duration(milliseconds: 100));
    expect(actions, ['restart:100']);
  });

  testWidgets('long pressing a bubble offers shutdown and restart',
      (tester) async {
    final actions = <String>[];
    await _pump(
      tester,
      devices: const [_local, _remote],
      onShutdown: (device) async => actions.add('shutdown:${device.id}'),
      onRestart: (device) async => actions.add('restart:${device.id}'),
    );
    await tester.longPress(find.byKey(const ValueKey('rustdevice-bubble-100')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.power_settings_new_rounded), findsOneWidget);
    expect(find.byIcon(Icons.restart_alt_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.power_settings_new_rounded));
    await tester.pump(const Duration(milliseconds: 100));
    expect(actions, ['shutdown:100']);
  });
}
