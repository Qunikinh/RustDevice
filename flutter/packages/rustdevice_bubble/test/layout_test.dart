import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

void main() {
  test('bubble layout is deterministic and keeps devices apart', () {
    final ids = List.generate(8, (index) => 'device-$index');
    final size = const Size(1000, 760);
    final spec = BubbleVisualSpec.forSize(size);
    final layout = BubbleLayout.compute(
      ids: ids,
      size: size,
      footprintRadius: spec.footprintRadius,
      topInset: spec.topInset,
      sideInset: spec.sideInset,
      bottomInset: spec.bottomInset,
      anchorId: ids.first,
    );
    final again = BubbleLayout.compute(
      ids: ids,
      size: size,
      footprintRadius: spec.footprintRadius,
      topInset: spec.topInset,
      sideInset: spec.sideInset,
      bottomInset: spec.bottomInset,
      anchorId: ids.first,
    );
    expect(layout.keys.toSet(), ids.toSet());
    for (final id in ids) {
      expect(again[id], layout[id]);
      final point = layout[id]!;
      expect(point.dx, greaterThanOrEqualTo(spec.footprintRadius));
      expect(point.dy, greaterThanOrEqualTo(spec.footprintRadius));
      expect(point.dx, lessThanOrEqualTo(size.width - spec.footprintRadius));
      expect(point.dy, lessThanOrEqualTo(size.height - spec.footprintRadius));
    }
    for (var i = 0; i < ids.length; i += 1) {
      for (var j = i + 1; j < ids.length; j += 1) {
        final distance = (layout[ids[i]]! - layout[ids[j]]!).distance;
        // The relaxation pass aims for two footprints between centres. A small tolerance keeps
        // this assertion about the natural scatter, not an exact packing arithmetic.
        expect(distance, greaterThan(spec.footprintRadius * 1.55));
      }
    }
  });

  test('capacity scales down for small surfaces', () {
    final desktop = BubbleVisualSpec.forSize(const Size(1200, 800));
    final phone = BubbleVisualSpec.forSize(const Size(390, 640));
    final desktopCapacity = desktop.capacityFor(const Size(1200, 800));
    final phoneCapacity = phone.capacityFor(const Size(390, 640));
    expect(desktopCapacity, greaterThan(phoneCapacity));
    expect(desktop.mainRadius, greaterThan(phone.mainRadius));
  });

  test('satellite positions are stable per device but vary between devices',
      () {
    final firstAngles = <String>{};
    BubbleDevice device(int i) => BubbleDevice(
          id: 'device-$i',
          name: 'Device $i',
          platform: 'Linux',
        );
    for (var i = 0; i < 12; i += 1) {
      final angles = satelliteAnglesFor(device(i));
      final again = satelliteAnglesFor(device(i));
      expect(angles, again);
      expect(angles[0], inInclusiveRange(-15.0, 195.0));
      expect(angles[1], inInclusiveRange(-15.0, 195.0));
      expect((angles[0] - angles[1]).abs(), greaterThanOrEqualTo(60.0));
      firstAngles.add(angles[0].toStringAsFixed(2));
    }
    // The exact values are deterministic, but the constellation must not repeat one template.
    expect(firstAngles.length, greaterThan(6));
  });

  test('big bubbles reuse the classic RustDesk card colour', () {
    const seed = '123456789Windows';
    final base = BubblePalette.rustDeskSeedColor(seed);
    final fill = BubblePalette.bubbleFill(seed, Brightness.dark);
    expect(BubblePalette.bubbleFill(seed, Brightness.dark), fill);
    expect(BubblePalette.bubbleFill(seed, Brightness.light), fill);
    expect(base.opacity, 1.0);
    expect(fill.opacity, lessThan(1.0));
    expect(fill.opacity, greaterThan(0.2));
    // Same channel colour as the original hash, with the original card alpha.
    expect(fill.red, base.red);
    expect(fill.green, base.green);
    expect(fill.blue, base.blue);
  });

  test('offline devices use a grey palette', () {
    const seed = '123456789Windows';
    final online = BubblePalette.bubbleFill(seed, Brightness.light);
    final offline = BubblePalette.bubbleFill(
      seed,
      Brightness.light,
      offline: true,
    );
    expect(offline, isNot(online));
    expect(BubblePalette.bubbleGlow(seed, Brightness.light, offline: true),
        equals(Colors.transparent));
  });

  test('agent bubbles keep clear of the two channel satellites', () {
    for (var i = 0; i < 8; i += 1) {
      final device = BubbleDevice(
        id: 'agent-$i',
        name: 'Agent $i',
        platform: 'Linux',
        agentAvailable: true,
      );
      final angles = satelliteAnglesFor(device);
      final agent = agentSatelliteAngleFor(device, angles);
      expect(agent, inInclusiveRange(-15.0, 195.0));
      expect((agent - angles[0]).abs(), greaterThanOrEqualTo(30.0));
      expect((agent - angles[1]).abs(), greaterThanOrEqualTo(30.0));
    }
  });

  test('uniform layout keeps dragged bubbles on their side and spreads evenly',
      () {
    const size = Size(1000, 760);
    const footprint = 70.0;
    const top = 44.0;
    const side = 12.0;
    const bottom = 42.0;
    const minimum = footprint * 2.0 * 0.92;
    final positions = <String, Offset>{
      'cur': const Offset(500, 380),
      'left': const Offset(180, 380),
      'right': const Offset(860, 300),
      'top': const Offset(500, 110),
    };
    final layout = BubbleLayout.uniformFromPositions(
      positions: positions,
      size: size,
      footprintRadius: footprint,
      topInset: top,
      sideInset: side,
      bottomInset: bottom,
      anchorId: 'cur',
    );
    expect(layout.keys.toSet(), positions.keys.toSet());
    expect((layout['cur']! - positions['cur']!).distance, lessThan(0.01));
    // Bubbles stay on the side they currently occupy rather than snapping to old slots.
    expect(layout['right']!.dx, greaterThan(layout['cur']!.dx + minimum * 0.6));
    expect(layout['left']!.dx, lessThan(layout['cur']!.dx - minimum * 0.6));
    expect(layout['top']!.dy, lessThan(layout['cur']!.dy - minimum * 0.6));
    // Other bubbles sit on one evenly spaced ring around the anchor.
    final radii = [
      for (final id in ['left', 'right', 'top'])
        (layout[id]! - layout['cur']!).distance,
    ];
    for (final radius in radii) {
      expect(radius, closeTo(radii.first, 8.0));
    }
    final ids = layout.keys.toList(growable: false);
    for (var i = 0; i < ids.length; i += 1) {
      for (var j = i + 1; j < ids.length; j += 1) {
        expect((layout[ids[i]]! - layout[ids[j]]!).distance,
            greaterThan(minimum * 0.9));
      }
      expect(
          layout[ids[i]]!.dx,
          inInclusiveRange(
              footprint + side - 0.01, size.width - footprint - side + 0.01));
      expect(
          layout[ids[i]]!.dy,
          inInclusiveRange(
              footprint + top - 0.01, size.height - footprint - bottom + 0.01));
    }
  });

  test('a dragged current bubble stays near its new side', () {
    const size = Size(1000, 760);
    final positions = <String, Offset>{
      'cur': const Offset(850, 380),
      'other': const Offset(220, 380),
    };
    final layout = BubbleLayout.uniformFromPositions(
      positions: positions,
      size: size,
      footprintRadius: 70,
      topInset: 44,
      sideInset: 12,
      bottomInset: 42,
      anchorId: 'cur',
    );
    expect(layout['cur']!.dx, greaterThan(size.width * 0.65));
    expect(layout['other']!.dx, lessThan(layout['cur']!.dx - 80));
    expect((layout['cur']! - layout['other']!).distance, greaterThan(100));
  });

  test('relax keeps the dropped bubble fixed and pushes neighbours apart', () {
    const size = Size(900, 700);
    const footprint = 60.0;
    const top = 30.0;
    const side = 20.0;
    const bottom = 30.0;
    final positions = <String, Offset>{
      'moved': const Offset(450, 350),
      'a': const Offset(470, 360),
      'b': const Offset(450, 520),
      'c': const Offset(680, 350),
    };
    final relaxed = BubbleLayout.relax(
      positions: positions,
      size: size,
      footprintRadius: footprint,
      topInset: top,
      sideInset: side,
      bottomInset: bottom,
      fixedIds: const {'moved'},
    );
    expect(relaxed['moved'], positions['moved']);
    expect(relaxed.keys.toSet(), positions.keys.toSet());
    final minimum = footprint * 2.0 * 0.92;
    expect((relaxed['a']! - relaxed['moved']!).distance,
        greaterThan((positions['a']! - positions['moved']!).distance));
    expect((relaxed['a']! - relaxed['moved']!).distance,
        greaterThan(minimum * 0.9));
    for (final point in relaxed.values) {
      expect(point.dx, greaterThanOrEqualTo(footprint + side - 0.01));
      expect(point.dx, lessThanOrEqualTo(size.width - footprint - side + 0.01));
      expect(point.dy, greaterThanOrEqualTo(footprint + top - 0.01));
      expect(
          point.dy, lessThanOrEqualTo(size.height - footprint - bottom + 0.01));
    }
  });

  test('relax resolves overlapping bubbles without crossing canvas bounds', () {
    const size = Size(600, 420);
    const footprint = 50.0;
    final positions = <String, Offset>{
      for (var i = 0; i < 4; i += 1)
        'd$i': Offset(300 + i * 2.0, 210 + i * 2.0),
    };
    final relaxed = BubbleLayout.relax(
      positions: positions,
      size: size,
      footprintRadius: footprint,
      topInset: 20,
      sideInset: 20,
      bottomInset: 20,
    );
    final minimum = footprint * 2.0 * 0.92;
    for (var i = 0; i < 4; i += 1) {
      final point = relaxed['d$i']!;
      expect(point.dx,
          inInclusiveRange(footprint + 20, size.width - footprint - 20));
      expect(point.dy,
          inInclusiveRange(footprint + 20, size.height - footprint - 20));
      for (var j = i + 1; j < 4; j += 1) {
        expect((relaxed['d$i']! - relaxed['d$j']!).distance,
            greaterThan(minimum * 0.8));
      }
    }
  });

  test('big bubbles use the classic card colour with white labels', () {
    const seed = '123456789Windows';
    final lightFill = BubblePalette.bubbleFill(seed, Brightness.light);
    final darkFill = BubblePalette.bubbleFill(seed, Brightness.dark);
    expect(lightFill, darkFill);
    expect(lightFill, BubblePalette.rustDeskCardColor(seed));
    expect(BubblePalette.bubbleText(Brightness.light), Colors.white);
    expect(BubblePalette.bubbleText(Brightness.dark), Colors.white);
    // Offline bubbles keep the grey treatment but still use white (dimmed) labels.
    expect(BubblePalette.bubbleText(Brightness.dark, offline: true),
        Colors.white.withOpacity(0.72));
  });

  test('single-channel links are solid; only both-channel links use a gradient',
      () {
    for (final brightness in Brightness.values) {
      final screen =
          BubblePalette.linkColors(BubbleMediaMode.screen, brightness);
      final audio = BubblePalette.linkColors(BubbleMediaMode.audio, brightness);
      final both = BubblePalette.linkColors(BubbleMediaMode.both, brightness);
      expect(screen, hasLength(2));
      expect(audio, hasLength(2));
      expect(both, hasLength(2));
      expect(screen.first, screen.last);
      expect(audio.first, audio.last);
      expect(both.first, isNot(both.last));
    }
    final lightScreen =
        BubblePalette.linkColors(BubbleMediaMode.screen, Brightness.light);
    final darkScreen =
        BubblePalette.linkColors(BubbleMediaMode.screen, Brightness.dark);
    expect(lightScreen.first.computeLuminance(),
        greaterThan(darkScreen.first.computeLuminance()));
  });

  test('big bubbles, satellites and link outlines share one light-grey edge',
      () {
    final expected = BubblePalette.edgeColor.withOpacity(0.96);
    expect(BubblePalette.bubbleBorder('seed-a', Brightness.light), expected);
    expect(BubblePalette.bubbleBorder('seed-b', Brightness.dark), expected);
    expect(
        BubblePalette.bubbleBorder('seed-c', Brightness.light, offline: true),
        BubblePalette.edgeColor.withOpacity(0.80));
    expect(BubblePalette.offlineBorder(Brightness.light),
        BubblePalette.edgeColor.withOpacity(0.80));
    expect(BubblePalette.linkArrowColor, isNot(Colors.white));
    // The unified grey is deliberately close to white so it reads as a soft rim on the white UI.
    expect(BubblePalette.edgeColor.computeLuminance(), greaterThan(0.7));
    expect(BubblePalette.edgeColor.computeLuminance(), lessThan(0.85));
  });

  test('device types have vector glyphs', () {
    expect(platformIconFor('Windows'), isNotNull);
    expect(platformIconFor('Android'), isNotNull);
    expect(platformLabelFor('Linux'), 'Linux');
  });
}
