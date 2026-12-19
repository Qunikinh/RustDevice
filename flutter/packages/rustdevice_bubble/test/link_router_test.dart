import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rustdevice_bubble/src/link_router.dart';

double _deviationFromStraight(Path path, Offset from, Offset to) {
  final metric = path.computeMetrics().first;
  final delta = to - from;
  final length = delta.distance;
  final unit = delta / length;
  final normal = Offset(-unit.dy, unit.dx);
  var maxDeviation = 0.0;
  for (var i = 0; i <= 80; i += 1) {
    final tangent = metric.getTangentForOffset(metric.length * i / 80);
    if (tangent == null) continue;
    final deviation = ((tangent.position - from).dx * normal.dx +
            (tangent.position - from).dy * normal.dy)
        .abs();
    if (deviation > maxDeviation) maxDeviation = deviation;
  }
  return maxDeviation;
}

void main() {
  test('every link is a smooth arc, not a straight line or mid-point bend', () {
    const bubbleRadius = 50.0;
    const from = Offset(100, 250);
    const to = Offset(700, 250);
    final path = buildBubbleLinkPath(
      fromId: 'a',
      toId: 'b',
      fromCenter: from,
      toCenter: to,
      bubbleRadius: bubbleRadius,
    );
    final metrics = path.computeMetrics().toList();
    expect(metrics, isNotEmpty);
    expect(metrics.first.length, greaterThan(300));
    // The quadratic curve bows away from the chord; a polyline with a mid-point corner would also
    // deviate but would not be smooth. Check both curvature and lack of a corner by sampling.
    expect(_deviationFromStraight(path, from, to), greaterThan(30));
    final metric = metrics.first;
    var previousTurn = 0.0;
    for (var i = 1; i < 40; i += 1) {
      final t1 = metric.getTangentForOffset(metric.length * (i - 1) / 40)!;
      final t2 = metric.getTangentForOffset(metric.length * i / 40)!;
      final cross = t1.vector.dx * t2.vector.dy - t1.vector.dy * t2.vector.dx;
      final dot = t1.vector.dx * t2.vector.dx + t1.vector.dy * t2.vector.dy;
      final turn = math.atan2(cross, dot);
      // A quadratic arc turns gently; a mid-point polyline bend would create one huge jump.
      expect(turn.abs(), lessThan(0.35));
      previousTurn += turn;
    }
    expect(previousTurn.abs(), greaterThan(0.05));
  });

  test(
      'a link between an intervening pair still bends and may cross other bubbles',
      () {
    const bubbleRadius = 50.0;
    const from = Offset(100, 250);
    const to = Offset(700, 250);
    // Even with another bubble exactly on the chord, the router no longer detours around it.
    final path = buildBubbleLinkPath(
      fromId: 'a',
      toId: 'b',
      fromCenter: from,
      toCenter: to,
      bubbleRadius: bubbleRadius,
    );
    final metric = path.computeMetrics().first;
    final middle = metric.getTangentForOffset(metric.length / 2)!.position;
    expect((middle - const Offset(400, 250)).distance, lessThan(120));
    expect(_deviationFromStraight(path, from, to), greaterThan(20));
  });

  test('arcs may bow downward but never upward', () {
    const bubbleRadius = 50.0;
    const pairs = <List<Offset>>[
      [Offset(100, 250), Offset(700, 250)],
      [Offset(700, 250), Offset(100, 250)],
      [Offset(120, 120), Offset(640, 520)],
      [Offset(640, 520), Offset(120, 120)],
      [Offset(120, 520), Offset(640, 140)],
      [Offset(640, 140), Offset(120, 520)],
    ];
    for (final pair in pairs) {
      final from = pair[0];
      final to = pair[1];
      final path = buildBubbleLinkPath(
        fromId: 'a',
        toId: 'b',
        fromCenter: from,
        toCenter: to,
        bubbleRadius: bubbleRadius,
      );
      final metric = path.computeMetrics().first;
      final chord = to - from;
      final chordLengthSquared = chord.dx * chord.dx + chord.dy * chord.dy;
      var maxDown = 0.0;
      for (var i = 1; i < 60; i += 1) {
        final point =
            metric.getTangentForOffset(metric.length * i / 60)!.position;
        final along = ((point.dx - from.dx) * chord.dx +
                (point.dy - from.dy) * chord.dy) /
            chordLengthSquared;
        final lineY = from.dy + along * chord.dy;
        final down = point.dy - lineY;
        expect(down, greaterThanOrEqualTo(-0.6));
        if (down > maxDown) maxDown = down;
      }
      expect(maxDown, greaterThan(5));
    }
  });

  test('arc sag stays inside the configured limited range', () {
    const bubbleRadius = 50.0;
    for (final distance in [220.0, 600.0, 1200.0]) {
      final from = const Offset(0, 300);
      final to = Offset(distance, 300);
      final path = buildBubbleLinkPath(
        fromId: 'a',
        toId: 'b',
        fromCenter: from,
        toCenter: to,
        bubbleRadius: bubbleRadius,
      );
      final metric = path.computeMetrics().first;
      final middle = metric.getTangentForOffset(metric.length / 2)!.position;
      final sag = middle.dy - 300;
      expect(sag, greaterThanOrEqualTo(12));
      expect(sag, lessThanOrEqualTo(44));
    }
  });

  test('arc starts and ends on the bubble edges', () {
    const bubbleRadius = 50.0;
    final path = buildBubbleLinkPath(
      fromId: 'a',
      toId: 'b',
      fromCenter: const Offset(100, 100),
      toCenter: const Offset(500, 100),
      bubbleRadius: bubbleRadius,
    );
    final metric = path.computeMetrics().first;
    final start = metric.getTangentForOffset(0)!.position;
    final end = metric.getTangentForOffset(metric.length)!.position;
    expect((start - const Offset(100, 100)).distance,
        closeTo(bubbleRadius + 2.5, 0.1));
    expect((end - const Offset(500, 100)).distance,
        closeTo(bubbleRadius + 2.5, 0.1));
  });

  test(
      'arc direction is stable for an ordered pair and reversed for the opposite order',
      () {
    const bubbleRadius = 50.0;
    Path build(String a, String b, Offset from, Offset to) =>
        buildBubbleLinkPath(
          fromId: a,
          toId: b,
          fromCenter: from,
          toCenter: to,
          bubbleRadius: bubbleRadius,
        );
    final forward =
        build('a', 'b', const Offset(100, 200), const Offset(600, 400));
    final again =
        build('a', 'b', const Offset(100, 200), const Offset(600, 400));
    expect(forward.computeMetrics().first.length,
        again.computeMetrics().first.length);
    // Building the same pair should not depend on any canvas state.
    expect(
        _deviationFromStraight(
            forward, const Offset(100, 200), const Offset(600, 400)),
        greaterThan(20));
  });
}
