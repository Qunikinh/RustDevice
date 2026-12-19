import 'dart:math' as math;
import 'dart:ui';

/// Spring/damper physics for the floating bubble canvas.
///
/// Bubbles behave like objects suspended in water:
/// * while dragged, a bubble is pulled toward the pointer by a stiff spring so it accelerates and
///   decelerates naturally instead of snapping;
/// * on release its velocity is carried over and damped by water drag, so it drifts and slows down;
/// * edges are soft: a bubble may overshoot the playable area and is pushed back by a boundary
///   spring instead of being clamped;
/// * bubbles repel each other smoothly, so neighbours move out of the way;
/// * free bubbles are pulled toward [targets] by a gentle spring for a tidy, evenly spaced layout;
/// * a tiny ambient current keeps the motion alive while the constellation settles.
class BubblePhysics {
  BubblePhysics();

  static const double followStiffness = 210;
  static const double followDamping = 25;
  static const double tidyStiffness = 3.2;
  static const double tidyDamping = 1.7;
  static const double waterDrag = 2.3;
  static const double repulsionStiffness = 18;
  static const double repulsionDamping = 7;
  // A bubble being dragged pushes its neighbours more gently than free bubbles push each other,
  // so the neighbour avoids the moving bubble without darting across the canvas.
  static const double draggedNeighbourScale = 0.5;
  static const double draggedNeighbourDamping = 5.0;
  static const double maxNeighbourSpeed = 280;
  static const double edgeStiffness = 44;
  static const double edgeDamping = 9;
  static const double ambientAmplitude = 4.2;
  static const double maxFollowSpeed = 2600;
  static const double maxFreeSpeed = 1600;
  static const double _settleSpeed = 3.0;
  static const double _settleDistance = 2.2;

  final Map<String, Offset> positions = {};
  final Map<String, Offset> velocities = {};
  final Map<String, Offset> targets = {};
  final Map<String, double> _phases = {};

  Size size = Size.zero;
  double footprintRadius = 60;
  double topInset = 40;
  double sideInset = 12;
  double bottomInset = 40;

  /// Id of the bubble currently following [pointer], or null.
  String? draggedId;
  Offset pointer = Offset.zero;
  double _time = 0;

  double get _left => footprintRadius + sideInset;
  double get _right =>
      math.max(_left, size.width - footprintRadius - sideInset);
  double get _top => footprintRadius + topInset;
  double get _bottom =>
      math.max(_top, size.height - footprintRadius - bottomInset);

  /// Minimum centre distance used for gentle repulsion; matches the layout spacing.
  double get minimumDistance => footprintRadius * 2.0 * 0.92;

  void configure({
    required Size size,
    required double footprintRadius,
    required double topInset,
    required double sideInset,
    required double bottomInset,
  }) {
    this.size = size;
    this.footprintRadius = footprintRadius;
    this.topInset = topInset;
    this.sideInset = sideInset;
    this.bottomInset = bottomInset;
  }

  void addBubble(String id, Offset position) {
    positions[id] = position;
    velocities.putIfAbsent(id, () => Offset.zero);
    _phases.putIfAbsent(id, () => _hash(id) % 6283 / 1000.0);
  }

  void removeBubble(String id) {
    positions.remove(id);
    velocities.remove(id);
    targets.remove(id);
    _phases.remove(id);
  }

  void clear() {
    positions.clear();
    velocities.clear();
    targets.clear();
    _phases.clear();
  }

  void setTargets(Map<String, Offset> next) {
    targets
      ..clear()
      ..addAll(next);
  }

  void startDrag(String id, Offset at) {
    draggedId = id;
    pointer = at;
    velocities.putIfAbsent(id, () => Offset.zero);
  }

  void updatePointer(Offset at) {
    pointer = at;
  }

  /// Release the dragged bubble. Its current velocity is kept so it drifts onward.
  void endDrag() {
    draggedId = null;
  }

  /// True while anything should still move; used to stop the ticker once the canvas is calm.
  bool get isAwake {
    if (draggedId != null) return true;
    for (final entry in positions.entries) {
      final velocity = velocities[entry.key] ?? Offset.zero;
      if (velocity.distanceSquared > _settleSpeed * _settleSpeed) return true;
      final target = targets[entry.key];
      if (target != null &&
          (entry.value - target).distanceSquared >
              _settleDistance * _settleDistance) {
        return true;
      }
    }
    return false;
  }

  /// Advance the simulation by [dt] seconds with sub-stepping for stability.
  void step(double dt) {
    final clamped = dt.clamp(0.0, 1.0 / 30).toDouble();
    if (clamped <= 0 || positions.isEmpty) return;
    final steps = math.max(1, (clamped / (1.0 / 120)).ceil());
    final h = clamped / steps;
    for (var i = 0; i < steps; i += 1) {
      _stepOnce(h);
    }
  }

  void _stepOnce(double h) {
    _time += h;
    final ids = positions.keys.toList(growable: false);
    final minDistance = minimumDistance;
    final influence = minDistance * 1.25;
    final accelerations = <String, Offset>{};

    for (final id in ids) {
      final position = positions[id]!;
      final velocity = velocities[id]!;
      Offset acceleration;

      if (id == draggedId) {
        // Stiff critically-damped spring: the bubble chases the pointer, lagging slightly so it
        // visibly accelerates and decelerates instead of teleporting.
        acceleration =
            (pointer - position) * followStiffness - velocity * followDamping;
      } else {
        acceleration = Offset.zero;
        final target = targets[id];
        if (target != null) {
          acceleration +=
              (target - position) * tidyStiffness - velocity * tidyDamping;
        }
        // Ambient current: a slow, deterministic drift that gives the water feel.
        final phase = _phases[id] ?? 0;
        acceleration += Offset(
              math.sin(_time * 0.83 + phase),
              math.cos(_time * 0.61 + phase * 1.7),
            ) *
            ambientAmplitude;

        // Soft boundary: push back proportionally to how far the bubble overshot.
        if (position.dx < _left) {
          acceleration += Offset((_left - position.dx) * edgeStiffness, 0);
        } else if (position.dx > _right) {
          acceleration += Offset((_right - position.dx) * edgeStiffness, 0);
        }
        if (position.dy < _top) {
          acceleration += Offset(0, (_top - position.dy) * edgeStiffness);
        } else if (position.dy > _bottom) {
          acceleration += Offset(0, (_bottom - position.dy) * edgeStiffness);
        }

        // Pairwise repulsion so neighbours steer around each other.
        for (final otherId in ids) {
          if (otherId == id) continue;
          final otherPosition = positions[otherId]!;
          var delta = position - otherPosition;
          var distance = delta.distance;
          if (distance >= influence) continue;
          final otherDragged = otherId == draggedId;
          final share = otherDragged ? 1.0 : 0.5;
          final pushScale = otherDragged ? draggedNeighbourScale : 1.0;
          if (distance < 0.01) {
            delta = Offset(1, 0);
            distance = 1;
          }
          final direction = delta / distance;
          final overlap = minDistance - distance;
          if (overlap > 0) {
            acceleration +=
                direction * (repulsionStiffness * overlap * share * pushScale);
          } else {
            // Gentle nudge before touching, strongest at the minimum distance.
            final ramp = (influence - distance) / (influence - minDistance);
            acceleration +=
                direction * (repulsionStiffness * 6 * ramp * share * pushScale);
          }
          // Damp head-on approach so bubbles glide past instead of bouncing.
          final rel = velocity - (velocities[otherId] ?? Offset.zero);
          final along = rel.dx * direction.dx + rel.dy * direction.dy;
          if (along < 0) {
            final damp =
                otherDragged ? draggedNeighbourDamping : repulsionDamping;
            acceleration += direction * (-along * damp * share);
          }
        }
      }
      accelerations[id] = acceleration;
    }

    for (final id in ids) {
      final position = positions[id]!;
      var velocity = velocities[id]! + (accelerations[id] ?? Offset.zero) * h;
      if (id != draggedId) {
        // Water drag slows the drift after a flick.
        final edge = _isOutside(position);
        final damping = waterDrag + (edge ? edgeDamping : 0.0);
        velocity *= math.exp(-damping * h);
        if (velocity.distance > maxFreeSpeed) {
          velocity = velocity / velocity.distance * maxFreeSpeed;
        }
        // While a bubble is being dragged, neighbours ease out of its way at a bounded speed so
        // the canvas stays controllable; the released bubble keeps its full inertia.
        if (draggedId != null && velocity.distance > maxNeighbourSpeed) {
          velocity = velocity / velocity.distance * maxNeighbourSpeed;
        }
      } else if (velocity.distance > maxFollowSpeed) {
        velocity = velocity / velocity.distance * maxFollowSpeed;
      }
      final next = position + velocity * h;
      positions[id] = next;
      velocities[id] = velocity;
    }
  }

  bool _isOutside(Offset position) =>
      position.dx < _left ||
      position.dx > _right ||
      position.dy < _top ||
      position.dy > _bottom;

  static int _hash(String value) {
    var hash = 0x811C9DC5;
    for (final code in value.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }
}
