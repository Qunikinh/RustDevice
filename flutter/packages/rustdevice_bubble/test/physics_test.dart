import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rustdevice_bubble/src/physics.dart';

const _size = Size(800, 600);
const _footprint = 70.0;

BubblePhysics _physics({
  required Map<String, Offset> positions,
  required Map<String, Offset> targets,
}) {
  final physics = BubblePhysics()
    ..configure(
      size: _size,
      footprintRadius: _footprint,
      topInset: 40,
      sideInset: 12,
      bottomInset: 40,
    );
  for (final entry in positions.entries) {
    physics.addBubble(entry.key, entry.value);
  }
  physics.setTargets(targets);
  return physics;
}

void _advance(BubblePhysics physics, double seconds) {
  const step = 1 / 60;
  final count = (seconds / step).round();
  for (var i = 0; i < count; i += 1) {
    physics.step(step);
  }
}

void main() {
  test('dragged bubble accelerates toward the pointer and follows smoothly',
      () {
    final physics = _physics(
      positions: {'a': const Offset(400, 300)},
      targets: {'a': const Offset(400, 300)},
    );
    physics.startDrag('a', const Offset(400, 300));
    // Flick the pointer to the right in small increments.
    for (var i = 1; i <= 12; i += 1) {
      physics.updatePointer(Offset(400 + i * 12.0, 300));
      physics.step(1 / 60);
    }
    // It should be moving in the pointer direction but still lagging behind it.
    expect(physics.velocities['a']!.dx, greaterThan(50));
    expect(physics.positions['a']!.dx, greaterThan(420));
    expect(physics.positions['a']!.dx, lessThan(544 - 2));
    // Holding the pointer still lets the bubble catch up with a soft settle.
    physics.updatePointer(const Offset(544, 300));
    _advance(physics, 1.2);
    expect((physics.positions['a']! - const Offset(544, 300)).distance,
        lessThan(2.5));
  });

  test('released bubble drifts with inertia and slows to a stop', () {
    final physics = _physics(
      positions: {'a': const Offset(400, 300)},
      targets: {'a': const Offset(400, 300)},
    );
    physics.startDrag('a', const Offset(400, 300));
    for (var i = 1; i <= 10; i += 1) {
      physics.updatePointer(Offset(400 + i * 18.0, 300));
      physics.step(1 / 60);
    }
    final release = physics.positions['a']!;
    final releaseSpeed = physics.velocities['a']!.distance;
    expect(releaseSpeed, greaterThan(80));
    // Ignore the tidy target for a pure inertia/damping check.
    physics.setTargets({'a': release});
    physics.endDrag();
    final samples = <double>[];
    var drift = 0.0;
    for (var i = 0; i < 300; i += 1) {
      physics.step(1 / 60);
      final travelled = (physics.positions['a']! - release).distance;
      if (travelled > drift) drift = travelled;
      samples.add(physics.velocities['a']!.distance);
    }
    expect(drift, greaterThan(40));
    expect(samples[0], lessThan(releaseSpeed));
    expect(samples[30], lessThan(samples[0] * 0.55));
    expect(samples.last, lessThan(3));
  });

  test('soft boundary allows overshoot, then drifts back inside', () {
    final physics = _physics(
      positions: {'a': const Offset(700, 300)},
      targets: {'a': const Offset(700, 300)},
    );
    final right = _size.width - _footprint - 12;
    physics.startDrag('a', const Offset(700, 300));
    // Drag and release beyond the playable right edge.
    for (var i = 1; i <= 16; i += 1) {
      physics.updatePointer(Offset(700 + i * 16.0, 300));
      physics.step(1 / 60);
    }
    final beforeRelease = physics.positions['a']!.dx;
    physics.endDrag();
    var maxX = beforeRelease;
    var sawOutside = beforeRelease > right;
    for (var i = 0; i < 480; i += 1) {
      physics.step(1 / 60);
      final x = physics.positions['a']!.dx;
      if (x > maxX) maxX = x;
      if (x > right) sawOutside = true;
    }
    expect(sawOutside, isTrue, reason: 'edges should be soft, not hard clamps');
    expect(maxX, greaterThan(right + 4));
    // It eventually returns inside the playable area and near the tidy target.
    final end = physics.positions['a']!;
    expect(end.dx, lessThanOrEqualTo(right + 4));
    expect((end - const Offset(700, 300)).distance, lessThan(12));
  });

  test('neighbours are pushed away while one bubble is dragged through', () {
    final physics = _physics(
      positions: {
        'a': const Offset(240, 300),
        'b': const Offset(460, 300),
        'c': const Offset(460, 460),
      },
      targets: {
        'a': const Offset(240, 300),
        'b': const Offset(460, 300),
        'c': const Offset(460, 460),
      },
    );
    physics.startDrag('a', const Offset(240, 300));
    physics.updatePointer(const Offset(460, 300));
    _advance(physics, 1.5);
    final b = physics.positions['b']!;
    // b should have been pushed off its target by the dragged bubble.
    expect((b - const Offset(460, 300)).distance, greaterThan(40));
    final distAB = (physics.positions['a']! - b).distance;
    expect(distAB, greaterThan(physics.minimumDistance * 0.8));
    // Released, the constellation relaxes and a/b spread out near their targets.
    physics.endDrag();
    _advance(physics, 8);
    final a = physics.positions['a']!;
    final bAfter = physics.positions['b']!;
    expect((a - bAfter).distance, greaterThan(physics.minimumDistance * 0.8));
    expect((bAfter - const Offset(460, 300)).distance, lessThan(12));
    expect((a - const Offset(240, 300)).distance, lessThan(12));
  });

  test('a dragged bubble pushes neighbours at a controlled speed', () {
    final physics = _physics(
      positions: {
        'a': const Offset(240, 300),
        'b': const Offset(460, 300),
      },
      targets: {
        'a': const Offset(240, 300),
        'b': const Offset(460, 300),
      },
    );
    physics.startDrag('a', const Offset(240, 300));
    physics.updatePointer(const Offset(460, 300));
    var maxSpeed = 0.0;
    for (var i = 0; i < 90; i += 1) {
      physics.step(1 / 60);
      final speed = physics.velocities['b']!.distance;
      if (speed > maxSpeed) maxSpeed = speed;
    }
    final moved = (physics.positions['b']! - const Offset(460, 300)).distance;
    expect(moved, greaterThan(40));
    expect(maxSpeed, lessThan(300));
  });

  test('constellation converges to a tidy evenly spaced layout', () {
    final targets = <String, Offset>{
      for (var i = 0; i < 6; i += 1)
        'd$i': Offset(150 + (i % 3) * 240.0, 190 + (i ~/ 3) * 220.0),
    };
    final positions = <String, Offset>{
      for (var i = 0; i < 6; i += 1) 'd$i': Offset(400, 300),
    };
    final physics = _physics(positions: positions, targets: targets);
    _advance(physics, 12);
    for (final id in targets.keys) {
      expect((physics.positions[id]! - targets[id]!).distance, lessThan(8));
    }
    for (var i = 0; i < 6; i += 1) {
      for (var j = i + 1; j < 6; j += 1) {
        final a = physics.positions['d$i']!;
        final b = physics.positions['d$j']!;
        expect((a - b).distance, greaterThan(130));
      }
    }
  });
}
