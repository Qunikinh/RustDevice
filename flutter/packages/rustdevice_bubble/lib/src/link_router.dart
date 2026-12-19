import 'dart:ui';

/// Builds a quadratic arc between two bubble centres and trims it at the bubble edges.
///
/// The control point uses the chord's downward normal, so links may sag downward but never bow
/// upward. Sag is limited to 16–40 px; vertical chords bow sideways by a stable per-pair choice.
Path buildBubbleLinkPath({
  required String fromId,
  required String toId,
  required Offset fromCenter,
  required Offset toCenter,
  required double bubbleRadius,
}) {
  final delta = toCenter - fromCenter;
  final distance = delta.distance;
  if (distance < 0.001 || fromId == toId) return Path();

  final unit = delta / distance;
  var normal = Offset(-unit.dy, unit.dx);
  // Screen Y grows downward; use the normal with positive Y.
  if (normal.dy < -0.001) normal = -normal;
  if (normal.dy.abs() < 0.001) {
    // Vertical chord: bow sideways by a stable per-pair choice.
    final sign = (_stableHash('$fromId|$toId') % 2 == 0) ? 1.0 : -1.0;
    normal = Offset(sign, 0);
  }

  final sag = (distance * 0.12).clamp(16.0, 40.0).toDouble();
  final midpoint = (fromCenter + toCenter) / 2;
  // A quadratic reaches half the control offset at its midpoint.
  final control = midpoint + normal * (sag * 2.0);
  final full = Path()
    ..moveTo(fromCenter.dx, fromCenter.dy)
    ..quadraticBezierTo(control.dx, control.dy, toCenter.dx, toCenter.dy);

  final metrics = full.computeMetrics().toList(growable: false);
  if (metrics.isEmpty) return Path();
  final metric = metrics.first;
  final edgeRadius = bubbleRadius + 2.5;
  final tStart = _boundaryT(metric, fromCenter, edgeRadius, fromStart: true);
  final tEnd = _boundaryT(metric, toCenter, edgeRadius, fromStart: false);
  if (tStart == null || tEnd == null || tEnd <= tStart) return Path();
  return metric.extractPath(metric.length * tStart, metric.length * tEnd);
}

/// Finds where the arc crosses the circle around [center] (scan + bisection).
double? _boundaryT(
  PathMetric metric,
  Offset center,
  double radius, {
  required bool fromStart,
}) {
  const steps = 96;
  double? insideT;
  for (var i = 0; i <= steps; i += 1) {
    final t = fromStart ? i / steps : 1 - i / steps;
    final point = metric.getTangentForOffset(metric.length * t)?.position;
    if (point == null) continue;
    if ((point - center).distance > radius) {
      if (insideT == null) return t;
      var inside = insideT;
      var outside = t;
      for (var i = 0; i < 20; i += 1) {
        final mid = (inside + outside) / 2;
        final midPoint =
            metric.getTangentForOffset(metric.length * mid)?.position;
        if (midPoint == null) break;
        if ((midPoint - center).distance > radius) {
          outside = mid;
        } else {
          inside = mid;
        }
      }
      return outside;
    }
    insideT = t;
  }
  return null;
}

int _stableHash(String value) {
  var hash = 0x811C9DC5;
  for (final code in value.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash;
}
