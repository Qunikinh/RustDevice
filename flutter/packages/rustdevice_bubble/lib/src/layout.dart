import 'dart:math' as math;
import 'dart:ui';

/// Deterministic placement for the bubble canvas: best-candidate sampling plus relaxation.
class BubbleLayout {
  BubbleLayout._();

  static Map<String, Offset> compute({
    required List<String> ids,
    required Size size,
    required double footprintRadius,
    required double topInset,
    required double sideInset,
    required double bottomInset,
    String? anchorId,
  }) {
    final result = <String, Offset>{};
    if (ids.isEmpty) return result;

    final left = footprintRadius + sideInset;
    final right = math.max(left, size.width - footprintRadius - sideInset);
    final top = footprintRadius + topInset;
    final bottom = math.max(top, size.height - footprintRadius - bottomInset);

    if (ids.length == 1) {
      result[ids.first] = Offset((left + right) / 2, (top + bottom) / 2);
      return result;
    }

    final anchor = anchorId != null && ids.contains(anchorId) ? anchorId : null;
    final first = anchor ?? ids.first;
    result[first] = Offset((left + right) / 2, (top + bottom) / 2);
    final placed = <Offset>[result[first]!];

    final ordered = <String>[
      if (anchor != null) ...[
        anchor,
        for (final id in ids)
          if (id != anchor) id
      ],
      if (anchor == null) ...ids,
    ];
    final used = <String>{first};

    for (final id in ordered) {
      if (used.contains(id)) continue;
      used.add(id);
      final random = math.Random(_seedFor(id));
      var best = _center(left, right, top, bottom);
      var bestDistance = -1.0;
      const candidates = 40;
      for (var i = 0; i < candidates; i += 1) {
        final candidate = Offset(
          left + random.nextDouble() * (right - left),
          top + random.nextDouble() * (bottom - top),
        );
        final distance = _minDistance(candidate, placed);
        if (distance > bestDistance) {
          best = candidate;
          bestDistance = distance;
        }
      }
      result[id] = best;
      placed.add(best);
    }

    const minDistanceFactor = 2.0;
    for (var pass = 0; pass < 18; pass += 1) {
      var moved = false;
      for (var i = 0; i < placed.length; i += 1) {
        for (var j = i + 1; j < placed.length; j += 1) {
          final delta = placed[j] - placed[i];
          final distance = delta.distance;
          final minimum = footprintRadius * minDistanceFactor * 0.92;
          if (distance <= 0.01 || distance >= minimum) continue;
          moved = true;
          final push = (minimum - distance) / 2.4;
          final direction = distance <= 0.01
              ? Offset(
                  math.cos((i * 1.7 + j * 0.9)),
                  math.sin((i * 1.7 + j * 0.9)),
                )
              : delta / distance;
          placed[i] = _clampToRect(
            placed[i] - direction * push,
            left,
            right,
            top,
            bottom,
          );
          placed[j] = _clampToRect(
            placed[j] + direction * push,
            left,
            right,
            top,
            bottom,
          );
        }
      }
      if (!moved) break;
    }

    for (var i = 0; i < placed.length; i += 1) {
      result[ordered[i]] = placed[i];
    }
    if (anchor == null) {
      result[ids.first] = placed[0];
    }
    return result;
  }

  /// Re-space the constellation evenly after a drag without sending bubbles back to a fixed
  /// pre-drag slot. The dragged/current bubble stays near where it was left; the other bubbles
  /// keep their current side around it and are placed on an evenly spaced ring. This is the
  /// post-drag layout: a bubble dropped on the right stays on the right.
  static Map<String, Offset> uniformFromPositions({
    required Map<String, Offset> positions,
    required Size size,
    required double footprintRadius,
    required double topInset,
    required double sideInset,
    required double bottomInset,
    String? anchorId,
  }) {
    if (positions.isEmpty) return <String, Offset>{};

    final left = footprintRadius + sideInset;
    final right = math.max(left, size.width - footprintRadius - sideInset);
    final top = footprintRadius + topInset;
    final bottom = math.max(top, size.height - footprintRadius - bottomInset);
    Offset clamp(Offset point) => Offset(
          point.dx.clamp(left, right).toDouble(),
          point.dy.clamp(top, bottom).toDouble(),
        );

    final result = <String, Offset>{
      for (final entry in positions.entries) entry.key: clamp(entry.value),
    };
    final ids = positions.keys.toList(growable: false);
    if (ids.length == 1) return result;

    final center = Offset((left + right) / 2, (top + bottom) / 2);
    var anchor = (anchorId != null && positions.containsKey(anchorId))
        ? anchorId
        : ids.first;
    if (anchorId == null || !positions.containsKey(anchorId)) {
      var best = double.infinity;
      for (final id in ids) {
        final distance = (clamp(positions[id]!) - center).distance;
        if (distance < best) {
          best = distance;
          anchor = id;
        }
      }
    }
    final anchorPosition = result[anchor]!;
    final others = ids.where((id) => id != anchor).toList(growable: false);
    final k = others.length;
    final minimum = footprintRadius * 2.0 * 0.92;

    final polar = <_Polar>[];
    for (var i = 0; i < k; i += 1) {
      final id = others[i];
      final delta = clamp(positions[id]!) - anchorPosition;
      final distance = delta.distance;
      final angle = distance < 1.0
          ? -math.pi / 2 + i * 2 * math.pi / k
          : math.atan2(delta.dy, delta.dx);
      polar.add(_Polar(id, angle, distance));
    }
    polar.sort((a, b) {
      final byAngle = a.angle.compareTo(b.angle);
      return byAngle != 0 ? byAngle : a.id.compareTo(b.id);
    });

    if (k == 1) {
      // Keep the single satellite on its current side; only enforce a readable gap and bounds.
      var angle = polar.first.angle;
      var radius =
          polar.first.distance.clamp(minimum, double.infinity).toDouble();
      var maxRadius =
          _rayToBounds(anchorPosition, angle, left, right, top, bottom);
      if (radius > maxRadius) radius = maxRadius;
      if (radius < minimum) {
        // The anchor is pinned to an edge and there is no room on this side; use the roomier side.
        final flipped = angle + math.pi;
        final flippedMax =
            _rayToBounds(anchorPosition, flipped, left, right, top, bottom);
        if (flippedMax > maxRadius) {
          angle = flipped;
          radius = math.min(minimum, flippedMax);
        }
      }
      result[polar.first.id] = clamp(
        anchorPosition + Offset(math.cos(angle), math.sin(angle)) * radius,
      );
      return result;
    }

    // Evenly spaced ring. Choose the direction and phase that keep bubbles closest to the sides
    // they currently occupy, so dragging a bubble from left to right keeps it on the right.
    final step = 2 * math.pi / k;
    double baseFor(int direction) {
      var sx = 0.0;
      var sy = 0.0;
      for (var i = 0; i < k; i += 1) {
        final t = polar[i].angle - direction * i * step;
        sx += math.cos(t);
        sy += math.sin(t);
      }
      return math.atan2(sy, sx);
    }

    double movementFor(int direction) {
      final base = baseFor(direction);
      var total = 0.0;
      for (var i = 0; i < k; i += 1) {
        total += _angleDistance(polar[i].angle, base + direction * i * step);
      }
      return total;
    }

    final direction = movementFor(1) <= movementFor(-1) ? 1 : -1;
    final base = baseFor(direction);
    var radius = math.max(minimum, minimum / (2 * math.sin(math.pi / k)));
    final maxFitting = math.min((right - left) / 2, (bottom - top) / 2);
    if (radius > maxFitting) radius = maxFitting;

    // If the anchor was dragged near an edge, bring it just far enough inside for the ring to
    // fit; it remains on the side the user dropped it rather than returning to its old slot.
    final anchored = Offset(
      anchorPosition.dx.clamp(left + radius, right - radius).toDouble(),
      anchorPosition.dy.clamp(top + radius, bottom - radius).toDouble(),
    );
    result[anchor] = anchored;
    for (var i = 0; i < k; i += 1) {
      final angle = base + direction * i * step;
      result[polar[i].id] = clamp(
        anchored + Offset(math.cos(angle), math.sin(angle)) * radius,
      );
    }
    return result;
  }

  static double _angleDistance(double a, double b) {
    var delta = (a - b).abs() % (2 * math.pi);
    if (delta > math.pi) delta = 2 * math.pi - delta;
    return delta;
  }

  static double _rayToBounds(
    Offset origin,
    double angle,
    double left,
    double right,
    double top,
    double bottom,
  ) {
    final dx = math.cos(angle);
    final dy = math.sin(angle);
    var distance = double.infinity;
    if (dx > 1e-6) {
      distance = math.min(distance, (right - origin.dx) / dx);
    } else if (dx < -1e-6) {
      distance = math.min(distance, (left - origin.dx) / dx);
    }
    if (dy > 1e-6) {
      distance = math.min(distance, (bottom - origin.dy) / dy);
    } else if (dy < -1e-6) {
      distance = math.min(distance, (top - origin.dy) / dy);
    }
    return distance.isFinite ? math.max(0.0, distance) : 0.0;
  }

  /// Relax the constellation around [fixedIds] (the dropped bubble), pushing neighbours apart and
  /// gently springing them toward their pre-drag positions.
  static Map<String, Offset> relax({
    required Map<String, Offset> positions,
    required Size size,
    required double footprintRadius,
    required double topInset,
    required double sideInset,
    required double bottomInset,
    Set<String> fixedIds = const <String>{},
    int iterations = 150,
  }) {
    if (positions.isEmpty) return <String, Offset>{};

    final left = footprintRadius + sideInset;
    final right = math.max(left, size.width - footprintRadius - sideInset);
    final top = footprintRadius + topInset;
    final bottom = math.max(top, size.height - footprintRadius - bottomInset);
    Offset clamp(Offset point) => Offset(
          point.dx.clamp(left, right).toDouble(),
          point.dy.clamp(top, bottom).toDouble(),
        );

    final result = <String, Offset>{
      for (final entry in positions.entries) entry.key: clamp(entry.value),
    };
    final preferred = Map<String, Offset>.of(result);
    final ids = positions.keys.toList(growable: false);
    final minDistance = footprintRadius * 2.0 * 0.92;
    final springIterations = math.max(0, iterations - 36);

    for (var iteration = 0; iteration < iterations; iteration += 1) {
      var moved = false;

      // Spring back toward the pre-drag layout; stop before the final projection passes.
      if (iteration < springIterations) {
        for (final id in ids) {
          if (fixedIds.contains(id)) continue;
          final current = result[id]!;
          final target = preferred[id]!;
          final delta = target - current;
          if (delta.distance > 0.01) {
            result[id] = clamp(current + delta * 0.012);
            moved = true;
          }
        }
      }

      // Pairwise repulsion; fixed bubbles never move.
      for (var i = 0; i < ids.length; i += 1) {
        for (var j = i + 1; j < ids.length; j += 1) {
          final idA = ids[i];
          final idB = ids[j];
          final aFixed = fixedIds.contains(idA);
          final bFixed = fixedIds.contains(idB);
          if (aFixed && bFixed) continue;
          final a = result[idA]!;
          final b = result[idB]!;
          var delta = b - a;
          var distance = delta.distance;
          if (distance >= minDistance) continue;
          if (distance < 0.01) {
            final angle = i * 1.7 + j * 0.9 + iteration * 0.01;
            delta = Offset(math.cos(angle), math.sin(angle));
            distance = 1.0;
          }
          final direction = delta / distance;
          final overlap = minDistance - distance;
          if (aFixed) {
            result[idB] = clamp(b + direction * overlap * 0.72);
          } else if (bFixed) {
            result[idA] = clamp(a - direction * overlap * 0.72);
          } else {
            result[idA] = clamp(a - direction * overlap * 0.35);
            result[idB] = clamp(b + direction * overlap * 0.35);
          }
          moved = true;
        }
      }

      if (!moved) break;
    }
    return result;
  }

  static Offset _center(
    double left,
    double right,
    double top,
    double bottom,
  ) =>
      Offset((left + right) / 2, (top + bottom) / 2);

  static double _minDistance(Offset point, List<Offset> placed) {
    var minimum = double.infinity;
    for (final other in placed) {
      final distance = (point - other).distance;
      if (distance < minimum) minimum = distance;
    }
    return minimum;
  }

  static Offset _clampToRect(
    Offset point,
    double left,
    double right,
    double top,
    double bottom,
  ) {
    return Offset(
      point.dx.clamp(left, right).toDouble(),
      point.dy.clamp(top, bottom).toDouble(),
    );
  }

  static int _seedFor(String id) {
    var hash = 0x811C9DC5;
    for (final code in id.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }
}

class _Polar {
  const _Polar(this.id, this.angle, this.distance);

  final String id;
  final double angle;
  final double distance;
}
