import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;

import 'layout.dart';
import 'link_router.dart';
import 'models.dart';
import 'platform_icon.dart';
import 'physics.dart';

/// Called when a bubble is dropped on another; `source` is the dragged/controlled side and
/// `target` the receiving/controlling side.
typedef BubbleConnectCallback = Future<void> Function(
  BubbleDevice source,
  BubbleDevice target,
  int mode,
);

/// Called when a screen/sound satellite is single-clicked.
typedef BubbleSourceToggleCallback = void Function(
  BubbleDevice device,
  int mode,
  bool enabled,
);

/// Called for the shutdown/restart actions of the long-press power menu.
typedef BubbleDeviceActionCallback = Future<void> Function(BubbleDevice device);

/// Called when a main bubble is double-tapped, with the screen position of the second tap.
typedef BubbleDeviceDoubleTapCallback = void Function(
  BubbleDevice device,
  Offset globalPosition,
);

/// A constellation of device bubbles with independent screen/sound satellites.
class BubbleDevicesView extends StatefulWidget {
  const BubbleDevicesView({
    super.key,
    required this.devices,
    this.links = const <BubbleLink>[],
    this.onConnect,
    this.onSelect,
    this.onShowAll,
    this.onDeviceTap,
    this.onDeviceDoubleTap,
    this.onToggleSource,
    this.onAgentTap,
    this.onShutdown,
    this.onRestart,
    this.canConnect,
    this.padding = const EdgeInsets.all(6),
  });

  final List<BubbleDevice> devices;
  final List<BubbleLink> links;
  final BubbleConnectCallback? onConnect;
  final ValueChanged<BubbleDevice>? onSelect;
  final VoidCallback? onShowAll;

  /// Main-bubble click: current device opens the remote hub, another device opens its management.
  final ValueChanged<BubbleDevice>? onDeviceTap;

  /// Main-bubble double-click: open the classic RustDesk three-dot peer menu at the tap position.
  final BubbleDeviceDoubleTapCallback? onDeviceDoubleTap;

  /// A satellite click toggles whether the device itself offers that channel as a source.
  final BubbleSourceToggleCallback? onToggleSource;

  /// The agent bubble click (DeepSeek Harness entry point).
  final ValueChanged<BubbleDevice>? onAgentTap;

  final BubbleDeviceActionCallback? onShutdown;
  final BubbleDeviceActionCallback? onRestart;

  /// Optional topology guard; defaults to allowing any two different devices.
  final bool Function(BubbleDevice source, BubbleDevice target)? canConnect;
  final EdgeInsets padding;

  @override
  State<BubbleDevicesView> createState() => _BubbleDevicesViewState();
}

class _DragState {
  _DragState({
    required this.source,
    required this.mode,
    required this.satellite,
    required this.position,
  });

  final BubbleDevice source;
  final int mode;
  final bool satellite;
  Offset position;
  String? hoverTargetId;
  String? invalidHoverTargetId;
}

class _DragCompletion {
  const _DragCompletion({
    required this.serial,
    required this.source,
    required this.mode,
    required this.from,
    required this.to,
    required this.success,
  });

  final int serial;
  final BubbleDevice source;
  final int mode;
  final Offset from;
  final Offset to;
  final bool success;
}

class _BubbleDevicesViewState extends State<BubbleDevicesView>
    with TickerProviderStateMixin {
  final GlobalKey _stackKey = GlobalKey();
  late final AnimationController _flow;
  late final AnimationController _linkReveal;
  late final Ticker _motionTicker;
  late final BubblePhysics _physics;
  bool _tickerRunning = false;
  Duration? _lastTick;
  bool _hasInitialized = false;
  bool _targetsDirty = false;

  /// Once the user has dragged a bubble, the tidy layout is derived from the current positions
  /// instead of fixed initial slots: a bubble dropped on the right stays on the right.
  bool _freeLayout = false;

  /// Reveal progress (0..1) for newly added links, keyed by from>to:mode.
  final Map<String, double> _linkProgress = {};
  List<String> _revealingLinkKeys = const [];

  /// Current positions of visible bubbles (owned by [_physics]).
  Map<String, Offset> _positions = {};
  Size? _lastSize;
  BubbleVisualSpec? _lastSpec;
  _DragState? _drag;
  String? _selectedId;
  String? _powerMenuDeviceId;
  final Map<String, Map<int, int>> _growTokens = {};
  _DragCompletion? _completion;
  int _completionSerial = 0;
  late final Set<String> _seenDeviceIds;
  Timer? _hintTimer;
  late String _transientHint;

  @override
  void initState() {
    super.initState();
    _seenDeviceIds = widget.devices.map((device) => device.id).toSet();
    _flow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    _linkReveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    )
      ..addListener(_onLinkRevealTick)
      ..addStatusListener(_onLinkRevealStatus);
    _physics = BubblePhysics();
    _motionTicker = createTicker(_onMotionTick);
    _transientHint = '';
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _motionTicker.dispose();
    _flow.dispose();
    _linkReveal.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BubbleDevicesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKeys = oldWidget.links.map(_linkKey).toSet();
    final newKeys = widget.links.map(_linkKey).toSet();
    final added = newKeys.difference(oldKeys).toList(growable: false);
    final removed = oldKeys.difference(newKeys);
    if (removed.isNotEmpty) {
      _linkProgress.removeWhere((key, _) => removed.contains(key));
    }
    if (added.isNotEmpty) {
      for (final key in added) {
        _linkProgress[key] = 0;
      }
      _revealingLinkKeys =
          <String>{..._revealingLinkKeys, ...added}.toList(growable: false);
      _linkReveal.forward(from: 0);
    }
  }

  void _onLinkRevealTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_linkReveal.value);
    setState(() {
      for (final key in _revealingLinkKeys) {
        _linkProgress[key] = t;
      }
    });
  }

  void _onLinkRevealStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_revealingLinkKeys.isNotEmpty && mounted) {
      setState(() {
        for (final key in _revealingLinkKeys) {
          _linkProgress[key] = 1.0;
        }
      });
    }
    _revealingLinkKeys = const [];
  }

  void _wakePhysics() {
    if (_tickerRunning || !mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startMotion();
      });
    } else {
      _startMotion();
    }
  }

  void _startMotion() {
    if (_tickerRunning || !mounted) return;
    _tickerRunning = true;
    _lastTick = null;
    _motionTicker.start();
  }

  void _onMotionTick(Duration elapsed) {
    final previous = _lastTick;
    _lastTick = elapsed;
    if (previous == null) return;
    final dt = (elapsed - previous).inMicroseconds / 1000000.0;
    if (dt <= 0) return;
    _physics.step(dt);
    setState(() {});
    if (!_physics.isAwake && _drag == null) {
      _motionTicker.stop();
      _tickerRunning = false;
      _lastTick = null;
    }
  }

  /// Restart the tidy layout: every free bubble drifts toward an evenly spaced constellation.
  /// Before any drag this uses the deterministic initial placement anchored on the current
  /// device; after a drag it re-spaces around the bubbles' current positions so the dropped
  /// bubble remains on the side where the user left it.
  void _recomputeTargets() {
    final size = _lastSize;
    final spec = _lastSpec;
    if (size == null || spec == null || _physics.positions.isEmpty) return;
    final ids = _physics.positions.keys.toList(growable: false);
    final anchorId = _currentDevice(_lastVisible.values.toList())?.id;
    _physics.setTargets(_freeLayout
        ? BubbleLayout.uniformFromPositions(
            positions: Map<String, Offset>.of(_physics.positions),
            size: size,
            footprintRadius: spec.footprintRadius,
            topInset: spec.topInset,
            sideInset: spec.sideInset,
            bottomInset: spec.bottomInset,
            anchorId: anchorId,
          )
        : BubbleLayout.compute(
            ids: ids,
            size: size,
            footprintRadius: spec.footprintRadius,
            topInset: spec.topInset,
            sideInset: spec.sideInset,
            bottomInset: spec.bottomInset,
            anchorId: anchorId,
          ));
    _targetsDirty = false;
  }

  Map<String, Offset> _resolvePositions(
    List<BubbleDevice> visible,
    BubbleVisualSpec spec,
    Size size,
    String? anchorId, {
    required Set<String> enteringIds,
    required bool sizeChanged,
  }) {
    if (visible.isEmpty) {
      _physics.clear();
      _positions = _physics.positions;
      return _positions;
    }
    final ids = visible.map((device) => device.id).toList(growable: false);
    final idSet = ids.toSet();
    final previousIds = _physics.positions.keys.toSet();
    _physics.configure(
      size: size,
      footprintRadius: spec.footprintRadius,
      topInset: spec.topInset,
      sideInset: spec.sideInset,
      bottomInset: spec.bottomInset,
    );
    final removed = previousIds.difference(idSet);
    for (final id in removed) {
      _physics.removeBubble(id);
    }
    final missing = ids
        .where((id) => !_physics.positions.containsKey(id))
        .toList(growable: false);
    final idsChanged = missing.isNotEmpty || removed.isNotEmpty;
    final auto = BubbleLayout.compute(
      ids: ids,
      size: size,
      footprintRadius: spec.footprintRadius,
      topInset: spec.topInset,
      sideInset: spec.sideInset,
      bottomInset: spec.bottomInset,
      anchorId: anchorId,
    );
    Map<String, Offset>? freeTargets;
    if (_freeLayout) {
      final layoutPositions = <String, Offset>{..._physics.positions};
      for (final id in missing) {
        layoutPositions[id] = auto[id]!;
      }
      freeTargets = BubbleLayout.uniformFromPositions(
        positions: layoutPositions,
        size: size,
        footprintRadius: spec.footprintRadius,
        topInset: spec.topInset,
        sideInset: spec.sideInset,
        bottomInset: spec.bottomInset,
        anchorId: anchorId,
      );
    }
    if (_targetsDirty || idsChanged || sizeChanged) {
      _physics.setTargets(freeTargets ?? auto);
      _targetsDirty = false;
    }
    final firstPlacement = !_hasInitialized;
    for (final id in missing) {
      final target = freeTargets?[id] ?? auto[id]!;
      final entry = firstPlacement || !enteringIds.contains(id)
          ? target
          : target + Offset(0, -spec.extent * 1.8);
      _physics.addBubble(id, entry);
    }
    _hasInitialized = true;
    _positions = _physics.positions;
    if (idsChanged || sizeChanged) _wakePhysics();
    return _positions;
  }

  @override
  Widget build(BuildContext context) {
    final copy = BubbleCopy.of(context);
    final brightness = Theme.of(context).brightness;
    return Padding(
      padding: widget.padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
            return const SizedBox.shrink();
          }
          final size = constraints.biggest;
          final spec = BubbleVisualSpec.forSize(size);
          final allDevices = _dedupe(widget.devices);
          final newIds = <String>{
            for (final device in allDevices)
              if (!_seenDeviceIds.contains(device.id)) device.id,
          };
          _seenDeviceIds.addAll(allDevices.map((device) => device.id));
          final visible = _visibleDevices(allDevices, spec, size);
          final hiddenCount = allDevices.length - visible.length;
          final current = _currentDevice(visible);
          var audioCount = 0;
          if (current != null) {
            for (final link in widget.links) {
              if (link.toId == current.id &&
                  BubbleMediaMode.hasAudio(link.mode)) {
                audioCount += 1;
              }
            }
          }
          final sizeChanged = _lastSize != null && _lastSize != size;
          _lastSize = size;
          _lastSpec = spec;
          final positions = _resolvePositions(
            visible,
            spec,
            size,
            current?.id,
            enteringIds: newIds,
            sizeChanged: sizeChanged,
          );

          _lastVisible
            ..clear()
            ..addEntries(visible.map((device) => MapEntry(device.id, device)));

          // Outgoing links light the source satellites; xN counts incoming audio on the hub.
          final routes = _routesFor(positions, spec, widget.links);

          final activeModes = <String, int>{};
          final bluetoothIds = <String>{};
          for (final link in widget.links) {
            final mode = BubbleMediaMode.normalize(link.mode);
            activeModes[link.fromId] = (activeModes[link.fromId] ?? 0) | mode;
            if (link.bluetooth) {
              bluetoothIds.add(link.fromId);
              bluetoothIds.add(link.toId);
            }
          }

          final dropActive = _drag != null;
          final source = _drag?.source;
          final visibleById = {
            for (final device in visible) device.id: device,
          };

          Widget buildNode(BubbleDevice device) {
            final center = positions[device.id];
            if (center == null) return const SizedBox.shrink();
            final validTarget = source != null &&
                source.id != device.id &&
                (widget.canConnect?.call(source, device) ?? true);
            final hovered = _drag?.hoverTargetId == device.id;
            final hiddenMode = _hiddenSatelliteMode(device.id);
            return Positioned(
              key: ValueKey('rustdevice-bubble-slot-${device.id}'),
              left: center.dx - spec.extent / 2,
              top: center.dy - spec.extent / 2,
              width: spec.extent,
              height: spec.extent,
              child: _BubbleNode(
                key: ValueKey('rustdevice-bubble-${device.id}'),
                device: device,
                spec: spec,
                brightness: brightness,
                copy: copy,
                activeModes: activeModes[device.id] ?? 0,
                linkedBluetooth: bluetoothIds.contains(device.id),
                connectedAudioCount: device.isCurrent ? audioCount : 0,
                showDropTarget: dropActive && validTarget,
                dropHovered: dropActive && hovered,
                selected: _selectedId == device.id,
                draggingSource: (_drag?.satellite ?? false) &&
                    _drag?.source.id == device.id,
                movingMain: _drag != null &&
                    !_drag!.satellite &&
                    _drag!.source.id == device.id,
                animateIn: newIds.contains(device.id),
                screenGrowToken: _growToken(device.id, BubbleMediaMode.screen),
                audioGrowToken: _growToken(device.id, BubbleMediaMode.audio),
                hiddenSatelliteMode: hiddenMode,
                onTap: () => _handleDeviceTap(device),
                onLongPress: () => _openPowerMenu(device),
                onDoubleTap: widget.onDeviceDoubleTap == null
                    ? null
                    : (global) => widget.onDeviceDoubleTap!(device, global),
                onMainPanStart: (global) => _startDrag(
                  device,
                  BubbleMediaMode.both,
                  false,
                  global,
                ),
                onMainPanUpdate: _updateDrag,
                onMainPanEnd: _endDrag,
                onSatelliteTap: (mode) => _toggleSource(device, mode),
                onSatellitePanStart: (mode, global) =>
                    _startDrag(device, mode, true, global),
                onSatellitePanUpdate: _updateDrag,
                onSatellitePanEnd: _endDrag,
                onAgentTap: () => widget.onAgentTap?.call(device),
              ),
            );
          }

          final hoveredId = _drag?.hoverTargetId;
          final hoveredDevice =
              hoveredId == null ? null : visibleById[hoveredId];
          final invalidHover =
              _drag?.invalidHoverTargetId != null && hoveredDevice == null;
          final dragHint = _drag == null
              ? null
              : hoveredDevice != null
                  ? '${copy.dragConnecting} · ${hoveredDevice.name} · ${copy.modeLabel(_drag!.mode)}'
                  : invalidHover
                      ? copy.invalidTarget
                      : copy.dragToDevice;

          // Keep the freely dragged bubble above its neighbours.
          final movingMainId =
              _drag != null && !_drag!.satellite ? _drag!.source.id : null;
          final nodeDevices = <BubbleDevice>[
            for (final device in visible)
              if (device.id != movingMainId) device,
            if (movingMainId != null && visibleById.containsKey(movingMainId))
              visibleById[movingMainId]!,
          ];

          final children = <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _LinkPainter(
                    links: widget.links,
                    routes: routes,
                    linkProgress: Map<String, double>.of(_linkProgress),
                    brightness: brightness,
                    animation: _flow,
                  ),
                ),
              ),
            ),
            for (final device in nodeDevices) buildNode(device),
            if (hiddenCount > 0 && _drag == null)
              Positioned(
                right: 14,
                bottom: 10,
                child: _OverflowChip(
                  text: '${copy.overflowPrefix} $hiddenCount',
                  onTap: widget.onShowAll,
                ),
              ),
            if (visible.length <= 1 && _drag == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 18,
                child: IgnorePointer(
                  child: Center(
                    child: _SoftText(text: copy.empty),
                  ),
                ),
              ),
            if (dragHint != null)
              Positioned(
                left: 24,
                right: 24,
                bottom: 16,
                child: IgnorePointer(
                  child: Center(
                    child: _SoftText(
                      text: dragHint,
                      strong: true,
                    ),
                  ),
                ),
              ),
            if (_transientHint.isNotEmpty)
              Positioned(
                left: 24,
                right: 24,
                bottom: _drag == null ? 16 : 54,
                child: IgnorePointer(
                  child: Center(
                    child: _SoftText(text: _transientHint, strong: true),
                  ),
                ),
              ),
          ];

          if (_drag != null && _drag!.satellite) {
            final drag = _drag!;
            children.add(
              Positioned(
                left: drag.position.dx - spec.mainRadius,
                top: drag.position.dy - spec.mainRadius,
                child: IgnorePointer(
                  child: _DragGhost(
                    device: drag.source,
                    spec: spec,
                    brightness: brightness,
                    satellite: drag.satellite ? drag.mode : null,
                  ),
                ),
              ),
            );
          }

          if (_completion != null) {
            final completion = _completion!;
            children.add(
              Positioned.fill(
                child: IgnorePointer(
                  child: _BubbleDragCompletion(
                    key: ValueKey('rustdevice-completion-${completion.serial}'),
                    completion: completion,
                    spec: spec,
                    brightness: brightness,
                    onDone: _finishCompletion,
                  ),
                ),
              ),
            );
          }

          final powerDevice = _powerMenuDeviceId == null
              ? null
              : visibleById[_powerMenuDeviceId];
          final powerCenter =
              powerDevice == null ? null : positions[powerDevice.id];
          if (powerDevice != null && powerCenter != null) {
            children.addAll(
              _powerMenuChildren(
                device: powerDevice,
                center: powerCenter,
                spec: spec,
              ),
            );
          }

          return RepaintBoundary(
            child: ClipRect(
              child: Stack(
                key: _stackKey,
                clipBehavior: Clip.none,
                children: children,
              ),
            ),
          );
        },
      ),
    );
  }

  List<BubbleDevice> _dedupe(List<BubbleDevice> devices) {
    final result = <BubbleDevice>[];
    final seen = <String>{};
    for (final device in devices) {
      if (seen.add(device.id)) result.add(device);
    }
    return result;
  }

  List<BubbleDevice> _visibleDevices(
    List<BubbleDevice> devices,
    BubbleVisualSpec spec,
    Size size,
  ) {
    final capacity = spec.capacityFor(size);
    final linkedIds = <String>{};
    for (final link in widget.links) {
      linkedIds.add(link.fromId);
      linkedIds.add(link.toId);
    }
    final ranked = devices.asMap().entries.toList()
      ..sort((a, b) {
        final pa = _priority(a.value, linkedIds);
        final pb = _priority(b.value, linkedIds);
        if (pa != pb) return pa.compareTo(pb);
        return a.key.compareTo(b.key);
      });
    // Priority chooses survivors only; data order is preserved to avoid jumps after gestures.
    final selected = ranked.take(capacity).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return selected.map((entry) => entry.value).toList(growable: false);
  }

  int _priority(BubbleDevice device, Set<String> linkedIds) {
    if (device.isCurrent) return 0;
    if (linkedIds.contains(device.id)) return 1;
    if (device.online) return 2;
    return 3;
  }

  BubbleDevice? _currentDevice(List<BubbleDevice> devices) {
    for (final device in devices) {
      if (device.isCurrent) return device;
    }
    return null;
  }

  Offset? _toLocal(Offset global) {
    final object = _stackKey.currentContext?.findRenderObject();
    if (object is! RenderBox) return null;
    return object.globalToLocal(global);
  }

  void _startDrag(
    BubbleDevice source,
    int mode,
    bool satellite,
    Offset global,
  ) {
    final copy = BubbleCopy.of(context);
    var effectiveMode = BubbleMediaMode.normalize(mode);
    if (satellite) {
      if (!source.sourceEnabled(effectiveMode)) {
        _showTransientHint(copy.sourceDisabled);
        return;
      }
    } else {
      // Main-bubble drag offers only currently enabled channels.
      effectiveMode = 0;
      if (source.screenEnabled) effectiveMode |= BubbleMediaMode.screen;
      if (source.audioEnabled) effectiveMode |= BubbleMediaMode.audio;
      if (effectiveMode == 0) {
        _showTransientHint(copy.sourceDisabled);
        return;
      }
    }
    final local = _toLocal(global);
    if (local == null) return;
    HapticFeedback.selectionClick();
    if (!satellite) {
      _physics.startDrag(source.id, local);
    }
    setState(() {
      _selectedId = null;
      _powerMenuDeviceId = null;
      _transientHint = '';
      _drag = _DragState(
        source: source,
        mode: effectiveMode,
        satellite: satellite,
        position: local,
      );
    });
    _wakePhysics();
  }

  List<Path?> _routesFor(
    Map<String, Offset> positions,
    BubbleVisualSpec spec,
    List<BubbleLink> links,
  ) {
    final key = StringBuffer()..write(spec.mainRadius.toStringAsFixed(2));
    final ids = positions.keys.toList(growable: false)..sort();
    for (final id in ids) {
      final point = positions[id]!;
      key
        ..write('|')
        ..write(id)
        ..write(':')
        ..write(point.dx.toStringAsFixed(1))
        ..write(',')
        ..write(point.dy.toStringAsFixed(1));
    }
    for (final link in links) {
      key
        ..write('|')
        ..write(link.fromId)
        ..write('>')
        ..write(link.toId)
        ..write(':')
        ..write(BubbleMediaMode.normalize(link.mode));
    }
    final routeKey = key.toString();
    if (_routeKey == routeKey) return _routes;
    final routes = <Path?>[];
    for (final link in links) {
      final from = positions[link.fromId];
      final to = positions[link.toId];
      if (from == null || to == null || link.fromId == link.toId) {
        routes.add(null);
        continue;
      }
      routes.add(buildBubbleLinkPath(
        fromId: link.fromId,
        toId: link.toId,
        fromCenter: from,
        toCenter: to,
        bubbleRadius: spec.mainRadius,
      ));
    }
    _routeKey = routeKey;
    _routes = List<Path?>.unmodifiable(routes);
    return _routes;
  }

  void _updateDrag(Offset global) {
    final drag = _drag;
    if (drag == null) return;
    final local = _toLocal(global);
    if (local == null) return;
    final hitRadius =
        _specForPointer().mainRadius + _specForPointer().satelliteRadius * 1.1;
    String? hoverId;
    String? invalidHoverId;
    var bestValidDistance = double.infinity;
    var bestAnyDistance = double.infinity;
    for (final entry in _positions.entries) {
      if (entry.key == drag.source.id) continue;
      final device = _deviceById(entry.key);
      if (device == null) continue;
      final distance = (local - entry.value).distance;
      if (distance > hitRadius) continue;
      if (distance < bestAnyDistance) {
        bestAnyDistance = distance;
        invalidHoverId = entry.key;
      }
      final allowed = widget.canConnect?.call(drag.source, device) ?? true;
      if (allowed && distance < bestValidDistance) {
        bestValidDistance = distance;
        hoverId = entry.key;
        invalidHoverId = null;
      }
    }
    if (!drag.satellite) {
      _physics.updatePointer(local);
    }
    setState(() {
      drag.position = local;
      drag.hoverTargetId = hoverId;
      drag.invalidHoverTargetId = hoverId == null ? invalidHoverId : null;
    });
  }

  BubbleVisualSpec _specForPointer() {
    final object = _stackKey.currentContext?.findRenderObject();
    if (object is RenderBox && object.hasSize) {
      return BubbleVisualSpec.forSize(object.size);
    }
    return BubbleVisualSpec.forSize(const Size(800, 600));
  }

  final Map<String, BubbleDevice> _lastVisible = {};
  String? _routeKey;
  List<Path?> _routes = const <Path?>[];

  BubbleDevice? _deviceById(String id) => _lastVisible[id];

  int _growToken(String id, int mode) => _growTokens[id]?[mode] ?? 0;

  int? _hiddenSatelliteMode(String id) {
    final drag = _drag;
    if (drag != null && drag.satellite && drag.source.id == id) {
      return drag.mode;
    }
    final completion = _completion;
    if (completion != null && completion.source.id == id) {
      return completion.mode;
    }
    return null;
  }

  void _bumpGrowToken(String id, int mode) {
    final modes = _growTokens.putIfAbsent(id, () => <int, int>{});
    modes[mode] = (modes[mode] ?? 0) + 1;
  }

  Offset _satelliteCenter(BubbleDevice source, int mode) {
    final center = _positions[source.id];
    if (center == null) return Offset.zero;
    final angles = satelliteAnglesFor(source);
    final angle = (mode == BubbleMediaMode.screen ? angles[0] : angles[1]) *
        math.pi /
        180;
    final spec = _specForPointer();
    return center +
        Offset(math.cos(angle), math.sin(angle)) * spec.satelliteDistance;
  }

  Future<void> _endDrag() async {
    final drag = _drag;
    if (drag == null) return;
    final targetId = drag.hoverTargetId;
    final target = targetId == null ? null : _lastVisible[targetId];
    final invalidHover = drag.invalidHoverTargetId != null;

    if (!drag.satellite) {
      // Let the bubble keep drifting with its current velocity, then tidy the constellation
      // around the current positions. The dropped bubble may stay on the side where it was
      // released; we only guarantee an even distribution (and readable gaps).
      _physics.endDrag();
      _freeLayout = true;
      _targetsDirty = true;
      _recomputeTargets();
      _wakePhysics();
      setState(() {
        _drag = null;
        _selectedId = null;
        _transientHint = '';
      });
      if (target != null) {
        await _requestConnect(drag.source, target, drag.mode);
        return;
      }
      if (invalidHover) {
        _showTransientHint(BubbleCopy.of(context).invalidTarget);
      }
      return;
    }

    if (target != null) {
      final connected = await _requestConnect(
        drag.source,
        target,
        drag.mode,
      );
      if (!mounted) return;
      _finishDrag(drag, success: connected);
      return;
    }

    if (invalidHover) {
      _showTransientHint(BubbleCopy.of(context).invalidTarget);
    }
    _finishDrag(drag, success: false);
  }

  void _finishDrag(_DragState drag, {required bool success}) {
    final from = drag.position;
    final targetAvailable = _positions.containsKey(drag.source.id);
    final to = success || !targetAvailable
        ? from
        : _satelliteCenter(drag.source, drag.mode);
    setState(() {
      _drag = null;
      _selectedId = null;
      _transientHint = '';
      _completion = _DragCompletion(
        serial: _completionSerial += 1,
        source: drag.source,
        mode: drag.mode,
        from: from,
        to: to,
        success: success,
      );
    });
  }

  void _finishCompletion() {
    final completion = _completion;
    if (completion == null || !mounted) return;
    setState(() {
      _completion = null;
      if (completion.success) {
        _bumpGrowToken(completion.source.id, completion.mode);
      }
    });
  }

  bool _hasLink(String a, String b, int mode) {
    var covered = 0;
    for (final link in widget.links) {
      if ((link.fromId == a && link.toId == b) ||
          (link.fromId == b && link.toId == a)) {
        covered |= BubbleMediaMode.normalize(link.mode);
      }
    }
    final normalized = BubbleMediaMode.normalize(mode);
    return (covered & normalized) == normalized;
  }

  Future<bool> _requestConnect(
    BubbleDevice source,
    BubbleDevice target,
    int mode,
  ) async {
    final copy = BubbleCopy.of(context);
    if (source.id == target.id) {
      _showTransientHint(copy.invalidTarget);
      return false;
    }
    final allowed = widget.canConnect?.call(source, target) ?? true;
    if (!allowed) {
      _showTransientHint(copy.invalidTarget);
      return false;
    }
    final normalized = BubbleMediaMode.normalize(mode);
    if ((normalized & BubbleMediaMode.screen) != 0 && !source.screenEnabled ||
        (normalized & BubbleMediaMode.audio) != 0 && !source.audioEnabled) {
      _showTransientHint(copy.sourceDisabled);
      return false;
    }
    if (_hasLink(source.id, target.id, normalized)) {
      _showTransientHint(copy.alreadyConnected);
      return false;
    }
    final connect = widget.onConnect;
    if (connect == null) return false;
    try {
      await connect(source, target, normalized);
      return true;
    } catch (_) {
      _showTransientHint(copy.connectFailed);
      return false;
    }
  }

  List<Widget> _powerMenuChildren({
    required BubbleDevice device,
    required Offset center,
    required BubbleVisualSpec spec,
  }) {
    final zh = Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
    final radius = math.max(18.0, spec.satelliteRadius * 1.35);
    final y = center.dy - spec.mainRadius - spec.satelliteRadius * 1.65;
    final dx = spec.mainRadius * 0.95;

    Widget action({
      required Offset at,
      required IconData icon,
      required String label,
      required BubbleDeviceActionCallback? onTap,
    }) {
      return Positioned(
        left: at.dx - radius,
        top: at.dy - radius,
        width: radius * 2,
        height: radius * 2,
        child: Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 400),
          child: Semantics(
            button: true,
            label: label,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _closePowerMenu();
                if (onTap != null) unawaited(onTap(device));
              },
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(
                    color: BubblePalette.edgeColor,
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.18),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                    BoxShadow(
                      color: const Color(0xFF60A5FA).withOpacity(0.22),
                      blurRadius: 18,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: radius * 1.02,
                  color: const Color(0xFF1E293B),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Render only supported actions; a single action is centered.
    final hasShutdown = widget.onShutdown != null;
    final hasRestart = widget.onRestart != null;
    final single = (hasShutdown ? 1 : 0) + (hasRestart ? 1 : 0) == 1;
    return [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _closePowerMenu,
        ),
      ),
      if (hasShutdown)
        action(
          at: Offset(center.dx + (single ? 0 : -dx), y),
          icon: Icons.power_settings_new_rounded,
          label: zh ? '关机' : 'Shut down',
          onTap: widget.onShutdown,
        ),
      if (hasRestart)
        action(
          at: Offset(center.dx + (single ? 0 : dx), y),
          icon: Icons.restart_alt_rounded,
          label: zh ? '重启' : 'Restart',
          onTap: widget.onRestart,
        ),
    ];
  }

  void _handleDeviceTap(BubbleDevice device) {
    if (!device.isCurrent) {
      setState(() {
        _selectedId = device.id;
      });
      widget.onSelect?.call(device);
    }
    widget.onDeviceTap?.call(device);
  }

  void _toggleSource(BubbleDevice device, int mode) {
    if (widget.onToggleSource == null) return;
    final enabled = device.sourceEnabled(mode);
    widget.onToggleSource!(device, mode, !enabled);
  }

  void _openPowerMenu(BubbleDevice device) {
    if (!device.online) return;
    // Without a power callback the menu has no actions.
    if (widget.onShutdown == null && widget.onRestart == null) return;
    setState(() {
      _drag = null;
      _selectedId = null;
      _powerMenuDeviceId = device.id;
    });
  }

  void _closePowerMenu() {
    if (_powerMenuDeviceId == null) return;
    setState(() {
      _powerMenuDeviceId = null;
    });
  }

  void _showTransientHint(String text) {
    _hintTimer?.cancel();
    setState(() {
      _transientHint = text;
    });
    _hintTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _transientHint = '';
      });
    });
  }
}

class _BubbleNode extends StatefulWidget {
  const _BubbleNode({
    super.key,
    required this.device,
    required this.spec,
    required this.brightness,
    required this.copy,
    required this.activeModes,
    required this.linkedBluetooth,
    required this.connectedAudioCount,
    required this.showDropTarget,
    required this.dropHovered,
    required this.selected,
    required this.draggingSource,
    required this.movingMain,
    required this.animateIn,
    required this.screenGrowToken,
    required this.audioGrowToken,
    required this.hiddenSatelliteMode,
    required this.onTap,
    required this.onLongPress,
    this.onDoubleTap,
    required this.onMainPanStart,
    required this.onMainPanUpdate,
    required this.onMainPanEnd,
    required this.onSatelliteTap,
    required this.onSatellitePanStart,
    required this.onSatellitePanUpdate,
    required this.onSatellitePanEnd,
    required this.onAgentTap,
  });

  final BubbleDevice device;
  final BubbleVisualSpec spec;
  final Brightness brightness;
  final BubbleCopy copy;
  final int activeModes;
  final bool linkedBluetooth;
  final int connectedAudioCount;
  final bool showDropTarget;
  final bool dropHovered;
  final bool selected;
  final bool draggingSource;
  final bool movingMain;
  final bool animateIn;
  final int screenGrowToken;
  final int audioGrowToken;
  final int? hiddenSatelliteMode;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(Offset globalPosition)? onDoubleTap;
  final void Function(Offset globalPosition) onMainPanStart;
  final void Function(Offset globalPosition) onMainPanUpdate;
  final VoidCallback onMainPanEnd;
  final void Function(int mode) onSatelliteTap;
  final void Function(int mode, Offset globalPosition) onSatellitePanStart;
  final void Function(Offset globalPosition) onSatellitePanUpdate;
  final VoidCallback onSatellitePanEnd;
  final VoidCallback onAgentTap;

  @override
  State<_BubbleNode> createState() => _BubbleNodeState();
}

class _BubbleNodeState extends State<_BubbleNode> {
  bool _mainHovered = false;
  int? _satelliteHovered;
  Offset? _doubleTapPosition;
  late final bool _animateIn;

  @override
  void initState() {
    super.initState();
    _animateIn = widget.animateIn;
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final device = widget.device;
    final copy = widget.copy;
    final dark = widget.brightness == Brightness.dark;
    final center = Offset(spec.extent / 2, spec.extent / 2);
    final mainRadius = spec.mainRadius;
    final satelliteRadius = spec.satelliteRadius;
    final satelliteAngles = satelliteAnglesFor(device);
    final screenSatelliteAngle = satelliteAngles[0];
    final audioSatelliteAngle = satelliteAngles[1];
    final audioSatelliteRadians = audioSatelliteAngle * math.pi / 180;
    final offline = !device.online;
    final textColor = BubblePalette.bubbleText(
      widget.brightness,
      offline: offline,
    );
    final fill = BubblePalette.bubbleFill(
      device.colorSeed,
      widget.brightness,
      offline: offline,
    );
    final border = BubblePalette.bubbleBorder(
      device.colorSeed,
      widget.brightness,
      offline: offline,
    );
    final glow = BubblePalette.bubbleGlow(
      device.colorSeed,
      widget.brightness,
      offline: offline,
    );
    final isActive = widget.activeModes != 0 && !offline;
    final accent = dark ? const Color(0xFF7FE7FF) : const Color(0xFF0EA5E9);
    final screenAccent = BubblePalette.screenColorFor(widget.brightness);
    final audioAccent = BubblePalette.audioColorFor(widget.brightness);
    final agentAccent = BubblePalette.agentColorFor(widget.brightness);
    final opacity = widget.draggingSource ? 0.35 : (offline ? 0.72 : 1.0);

    final tooltipLines = <String>[
      if (device.name.isNotEmpty) device.name,
      if (device.details.isNotEmpty) device.details,
      '${platformLabelFor(device.platform)} · ${device.online ? copy.online : copy.offline}',
      if (!device.screenEnabled) copy.sourceDisabled,
      if (!device.audioEnabled) copy.sourceDisabled,
      if (device.agentAvailable) copy.agentTooltip,
      if (device.isCurrent) copy.currentBadge,
      if (device.isNearby) copy.nearbyTooltip,
      if (widget.linkedBluetooth) copy.bluetoothTooltip,
    ];

    Widget ring({
      required double radius,
      required Color color,
      required double width,
      List<BoxShadow>? shadows,
    }) {
      return Positioned(
        left: center.dx - radius,
        top: center.dy - radius,
        width: radius * 2,
        height: radius * 2,
        child: IgnorePointer(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: width),
              boxShadow: shadows,
            ),
          ),
        ),
      );
    }

    final rings = <Widget>[
      if (widget.selected)
        ring(
          radius: mainRadius + 4,
          color: textColor.withOpacity(0.28),
          width: 1.2,
        ),
      if (widget.showDropTarget)
        ring(
          radius: mainRadius + 8,
          color: accent.withOpacity(widget.dropHovered ? 0.95 : 0.42),
          width: widget.dropHovered ? 2.2 : 1.3,
          shadows: widget.dropHovered
              ? [
                  BoxShadow(
                    color: accent.withOpacity(0.38),
                    blurRadius: 18,
                    spreadRadius: 2,
                  ),
                ]
              : null,
        ),
    ];

    final nameStyle = TextStyle(
      fontSize: mainRadius * 0.20,
      fontWeight: FontWeight.w700,
      color: textColor,
      height: 1.08,
      letterSpacing: 0.1,
      shadows: dark
          ? [
              Shadow(
                color: Colors.black.withOpacity(0.28),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ]
          : null,
    );

    final mainCircle = Container(
      width: mainRadius * 2,
      height: mainRadius * 2,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.05,
          colors: [
            Color.lerp(fill, Colors.white, dark ? 0.22 : 0.36)!
                .withOpacity(fill.opacity),
            fill,
            Color.lerp(
              fill,
              dark ? Colors.black : const Color(0xFF1E3A8A),
              dark ? 0.28 : 0.18,
            )!
                .withOpacity(fill.opacity),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
        border: Border.all(
          color: border,
          width: isActive || widget.dropHovered ? 2.0 : 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: glow,
            blurRadius: isActive ? 30 : 22,
            spreadRadius: isActive ? 2 : 0,
          ),
          BoxShadow(
            color: Colors.black.withOpacity(dark ? 0.28 : 0.10),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          mainRadius * 0.43,
          mainRadius * 0.12,
          mainRadius * 0.43,
          mainRadius * 0.32,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            BubblePlatformGlyph(
              platform: device.platform,
              size: mainRadius * 0.50,
              // Match the classic peer cards: the platform glyphs are pure white regardless of
              // the bubble's label colour/theme.
              color: Colors.white,
            ),
            SizedBox(height: mainRadius * 0.08),
            Flexible(
              child: Text(
                device.name.isEmpty ? device.id : device.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: nameStyle,
              ),
            ),
          ],
        ),
      ),
    );

    final mainBubble = Tooltip(
      message: tooltipLines.join('\n'),
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        cursor: widget.movingMain
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        onEnter: (_) => setState(() => _mainHovered = true),
        onExit: (_) => setState(() => _mainHovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onDoubleTapDown: widget.onDoubleTap == null
              ? null
              : (details) => _doubleTapPosition = details.globalPosition,
          onDoubleTap: widget.onDoubleTap == null
              ? null
              : () => widget.onDoubleTap!(_doubleTapPosition ?? Offset.zero),
          onPanStart: (details) =>
              widget.onMainPanStart(details.globalPosition),
          onPanUpdate: (details) =>
              widget.onMainPanUpdate(details.globalPosition),
          onPanEnd: (_) => widget.onMainPanEnd(),
          onPanCancel: widget.onMainPanEnd,
          child: AnimatedScale(
            scale: widget.movingMain
                ? 1.06
                : (_mainHovered && !widget.draggingSource ? 1.035 : 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: mainCircle,
          ),
        ),
      ),
    );

    Widget smallBubble({
      required int hoverKey,
      required Key key,
      required double angleDegrees,
      required IconData icon,
      required Color color,
      required bool enabled,
      required bool active,
      required String tooltip,
      required VoidCallback? onTap,
      required void Function(Offset globalPosition)? onPanStart,
      required void Function(Offset globalPosition)? onPanUpdate,
      required VoidCallback? onPanEnd,
      bool showSlash = false,
      bool hidden = false,
      bool animateAppearance = false,
      int growToken = 0,
      double? radius,
    }) {
      final bubbleRadius = radius ?? satelliteRadius;
      final angle = angleDegrees * math.pi / 180;
      final bubbleCenter = Offset(
        center.dx + math.cos(angle) * spec.satelliteDistance,
        center.dy + math.sin(angle) * spec.satelliteDistance,
      );
      final hovered = _satelliteHovered == hoverKey;
      final base = enabled
          ? color
          : (dark ? const Color(0xFF4B5563) : const Color(0xFFB6BEC9));
      final glowActive = enabled && active;
      final iconColor = enabled
          ? BubblePalette.satelliteIconColor(widget.brightness)
          : (dark ? Colors.white.withOpacity(0.72) : const Color(0xFF475569));
      final slashColor = dark
          ? Colors.white.withOpacity(0.90)
          : const Color(0xFF1F2937).withOpacity(0.82);
      final visual = Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(base, Colors.white, enabled ? 0.32 : 0.18)!,
              base,
              Color.lerp(base, Colors.black, enabled ? 0.16 : 0.10)!,
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
          border: Border.all(
            color:
                BubblePalette.edgeColor.withOpacity(glowActive ? 0.98 : 0.88),
            width: glowActive ? 2.0 : 1.5,
          ),
          boxShadow: [
            if (enabled)
              BoxShadow(
                color: color.withOpacity(glowActive ? 0.55 : 0.28),
                blurRadius: glowActive ? 18 : 10,
                spreadRadius: glowActive ? 1 : 0,
              ),
            BoxShadow(
              color: Colors.black.withOpacity(dark ? 0.30 : 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              icon,
              size: bubbleRadius * 1.05,
              color: iconColor,
            ),
            if (showSlash)
              IgnorePointer(
                child: Transform.rotate(
                  angle: -math.pi / 4,
                  child: Container(
                    key: ValueKey(
                      'rustdevice-bubble-${widget.device.id}-slash-$hoverKey',
                    ),
                    width: bubbleRadius * 1.45,
                    height: math.max(1.8, bubbleRadius * 0.14),
                    decoration: BoxDecoration(
                      color: slashColor,
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.22),
                          blurRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
      final hasGrowToken = growToken > 0;
      final growing = hasGrowToken || animateAppearance
          ? TweenAnimationBuilder<double>(
              key: ValueKey(
                'rustdevice-grow-${widget.device.id}-$hoverKey-$growToken',
              ),
              tween: Tween<double>(begin: 0, end: 1),
              duration: hasGrowToken
                  ? const Duration(milliseconds: 620)
                  : const Duration(milliseconds: 900),
              curve: hasGrowToken
                  ? Curves.easeOutBack
                  : const Interval(0.24, 1.0, curve: Curves.easeOutBack),
              builder: (context, value, child) => Transform.scale(
                scale: value,
                child: child,
              ),
              child: visual,
            )
          : visual;

      Widget body = MouseRegion(
        cursor: onPanStart == null
            ? SystemMouseCursors.click
            : SystemMouseCursors.grab,
        onEnter: (_) => setState(() => _satelliteHovered = hoverKey),
        onExit: (_) {
          if (_satelliteHovered == hoverKey) {
            setState(() => _satelliteHovered = null);
          }
        },
        child: Tooltip(
          message: tooltip,
          waitDuration: const Duration(milliseconds: 500),
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onPanStart: onPanStart == null
                ? null
                : (details) => onPanStart(details.globalPosition),
            onPanUpdate: onPanUpdate == null
                ? null
                : (details) => onPanUpdate(details.globalPosition),
            onPanEnd: onPanEnd == null ? null : (_) => onPanEnd(),
            onPanCancel: onPanEnd,
            child: AnimatedScale(
              scale: hovered ? 1.08 : 1.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              child: growing,
            ),
          ),
        ),
      );
      // Keep this wrapper structure stable or the in-flight pan gesture is cancelled.
      body = IgnorePointer(
        ignoring: hidden,
        child: Opacity(opacity: hidden ? 0 : 1, child: body),
      );
      return Positioned(
        left: bubbleCenter.dx - bubbleRadius,
        top: bubbleCenter.dy - bubbleRadius,
        width: bubbleRadius * 2,
        height: bubbleRadius * 2,
        child: body,
      );
    }

    Widget satellite({
      required int mode,
      required double angleDegrees,
      required IconData icon,
      required Color color,
    }) {
      final enabled = device.online && device.sourceEnabled(mode);
      final active = enabled && (widget.activeModes & mode) != 0;
      final disabledReason = device.online ? copy.sourceDisabled : copy.offline;
      final growToken = mode == BubbleMediaMode.screen
          ? widget.screenGrowToken
          : widget.audioGrowToken;
      return smallBubble(
        hoverKey: mode,
        key: ValueKey('rustdevice-bubble-${widget.device.id}-sat-$mode'),
        angleDegrees: angleDegrees,
        icon: icon,
        color: color,
        enabled: enabled,
        active: active,
        tooltip: enabled ? copy.satelliteTooltip(mode) : disabledReason,
        showSlash: device.online && !enabled,
        hidden: widget.hiddenSatelliteMode == mode,
        animateAppearance: _animateIn,
        growToken: growToken,
        onTap: () => widget.onSatelliteTap(mode),
        onPanStart: enabled
            ? (global) => widget.onSatellitePanStart(mode, global)
            : null,
        onPanUpdate: enabled ? widget.onSatellitePanUpdate : null,
        onPanEnd: enabled ? widget.onSatellitePanEnd : null,
      );
    }

    Widget agentBubble() {
      final enabled = device.online;
      return smallBubble(
        hoverKey: 4,
        key: ValueKey('rustdevice-bubble-${widget.device.id}-agent'),
        angleDegrees: agentSatelliteAngleFor(device, satelliteAngles),
        icon: Icons.auto_awesome_rounded,
        color: agentAccent,
        enabled: enabled,
        active: false,
        tooltip: copy.agentTooltip,
        // An offline device simply greys out; only a manual source close shows a slash.
        showSlash: false,
        animateAppearance: _animateIn,
        onTap: widget.onAgentTap,
        onPanStart: null,
        onPanUpdate: null,
        onPanEnd: null,
      );
    }

    final content = Opacity(
      opacity: opacity,
      child: SizedBox(
        width: spec.extent,
        height: spec.extent,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ...rings,
            Positioned(
              left: center.dx - mainRadius,
              top: center.dy - mainRadius,
              width: mainRadius * 2,
              height: mainRadius * 2,
              child: mainBubble,
            ),
            if (device.isCurrent)
              Positioned(
                left: 0,
                right: 0,
                top: center.dy - mainRadius - 11,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF22D3EE), Color(0xFF8B5CF6)],
                        ),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.45),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF38BDF8).withOpacity(0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        copy.currentBadge,
                        style: const TextStyle(
                          fontSize: 8.6,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.7,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (device.isNearby || widget.linkedBluetooth)
              Positioned(
                left: center.dx + mainRadius * 0.64 - 11,
                top: center.dy - mainRadius * 0.64 - 11,
                child: IgnorePointer(
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.linkedBluetooth
                          ? audioAccent
                          : (dark
                              ? Colors.white.withOpacity(0.18)
                              : Colors.white.withOpacity(0.80)),
                      border: Border.all(
                        color: widget.linkedBluetooth
                            ? Colors.white.withOpacity(0.85)
                            : (dark
                                ? Colors.white.withOpacity(0.38)
                                : Colors.white.withOpacity(0.95)),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: widget.linkedBluetooth
                              ? audioAccent.withOpacity(0.45)
                              : Colors.black.withOpacity(dark ? 0.42 : 0.14),
                          blurRadius: widget.linkedBluetooth ? 12 : 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.bluetooth_rounded,
                      size: 13,
                      color: widget.linkedBluetooth
                          ? (dark ? Colors.white : const Color(0xFF12305A))
                          : textColor.withOpacity(0.75),
                    ),
                  ),
                ),
              ),
            satellite(
              mode: BubbleMediaMode.screen,
              angleDegrees: screenSatelliteAngle,
              icon: Icons.monitor_rounded,
              color: screenAccent,
            ),
            satellite(
              mode: BubbleMediaMode.audio,
              angleDegrees: audioSatelliteAngle,
              icon: Icons.volume_up_rounded,
              color: audioAccent,
            ),
            if (device.agentAvailable) agentBubble(),
            if (device.isCurrent && widget.connectedAudioCount > 1)
              Positioned(
                left: center.dx +
                    math.cos(audioSatelliteRadians) * spec.satelliteDistance +
                    satelliteRadius * 0.35,
                top: center.dy +
                    math.sin(audioSatelliteRadians) * spec.satelliteDistance -
                    satelliteRadius * 1.30,
                child: IgnorePointer(
                  child: Tooltip(
                    message: copy.audioSources(widget.connectedAudioCount),
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: dark ? const Color(0xFF121B2E) : Colors.white,
                        border: Border.all(
                          color: audioAccent.withOpacity(0.9),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: audioAccent.withOpacity(0.35),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Text(
                        '×${widget.connectedAudioCount}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: dark ? Colors.white : const Color(0xFF4B2BB0),
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return content;
  }
}

class _DragGhost extends StatelessWidget {
  const _DragGhost({
    required this.device,
    required this.spec,
    required this.brightness,
    required this.satellite,
  });

  final BubbleDevice device;
  final BubbleVisualSpec spec;
  final Brightness brightness;
  final int? satellite;

  @override
  Widget build(BuildContext context) {
    final dark = brightness == Brightness.dark;
    final mainRadius = spec.mainRadius;
    final satelliteRadius = spec.satelliteRadius;
    if (satellite != null) {
      final isScreen = satellite == BubbleMediaMode.screen;
      final color = isScreen
          ? BubblePalette.screenColorFor(brightness)
          : BubblePalette.audioColorFor(brightness);
      final icon = isScreen ? Icons.monitor_rounded : Icons.volume_up_rounded;
      final iconColor = BubblePalette.satelliteIconColor(brightness);
      return SizedBox(
        width: mainRadius * 2,
        height: mainRadius * 2,
        child: Center(
          child: Opacity(
            opacity: 0.96,
            child: Container(
              width: satelliteRadius * 2.15,
              height: satelliteRadius * 2.15,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(color, Colors.white, 0.32)!,
                    color,
                  ],
                ),
                border: Border.all(
                  color: BubblePalette.edgeColor.withOpacity(0.96),
                  width: 1.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withOpacity(0.55),
                    blurRadius: 22,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(icon, size: satelliteRadius * 1.15, color: iconColor),
            ),
          ),
        ),
      );
    }

    final fill = BubblePalette.bubbleFill(device.colorSeed, brightness);
    final border = BubblePalette.bubbleBorder(device.colorSeed, brightness);
    final glow = BubblePalette.bubbleGlow(device.colorSeed, brightness);
    final textColor = BubblePalette.bubbleText(brightness);
    return SizedBox(
      width: mainRadius * 2,
      height: mainRadius * 2,
      child: Center(
        child: Transform.scale(
          scale: 1.06,
          child: Opacity(
            opacity: 0.96,
            child: Container(
              width: mainRadius * 2,
              height: mainRadius * 2,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.35, -0.45),
                  radius: 1.05,
                  colors: [
                    Color.lerp(fill, Colors.white, dark ? 0.22 : 0.36)!
                        .withOpacity(fill.opacity),
                    fill,
                  ],
                ),
                border: Border.all(color: border, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: glow,
                    blurRadius: 32,
                    spreadRadius: 3,
                  ),
                  BoxShadow(
                    color: Colors.black.withOpacity(0.28),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  mainRadius * 0.43,
                  mainRadius * 0.12,
                  mainRadius * 0.43,
                  mainRadius * 0.32,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BubblePlatformGlyph(
                      platform: device.platform,
                      size: mainRadius * 0.50,
                      color: Colors.white,
                    ),
                    SizedBox(height: mainRadius * 0.08),
                    Flexible(
                      child: Text(
                        device.name.isEmpty ? device.id : device.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: mainRadius * 0.20,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                          height: 1.08,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BubbleDragCompletion extends StatelessWidget {
  const _BubbleDragCompletion({
    super.key,
    required this.completion,
    required this.spec,
    required this.brightness,
    required this.onDone,
  });

  final _DragCompletion completion;
  final BubbleVisualSpec spec;
  final Brightness brightness;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final mainRadius = spec.mainRadius;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: completion.success
          ? const Duration(milliseconds: 760)
          : const Duration(milliseconds: 360),
      curve: completion.success ? Curves.easeInOutCubic : Curves.easeOutCubic,
      onEnd: onDone,
      builder: (context, value, child) {
        final center = completion.success
            ? completion.from
            : Offset.lerp(completion.from, completion.to, value)!;
        final opacity = completion.success ? (1 - value).clamp(0.0, 1.0) : 1.0;
        final scale = completion.success ? 1 - 0.55 * value : 1.0;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: center.dx - mainRadius,
              top: center.dy - mainRadius,
              child: Opacity(
                opacity: opacity,
                child: Transform.scale(
                  scale: scale,
                  child: _DragGhost(
                    device: completion.source,
                    spec: spec,
                    brightness: brightness,
                    satellite: completion.mode,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _OverflowChip extends StatelessWidget {
  const _OverflowChip({required this.text, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xFF172235).withOpacity(0.92)
                  : Colors.white.withOpacity(0.92),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: dark
                    ? Colors.white.withOpacity(0.14)
                    : Colors.black.withOpacity(0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(dark ? 0.35 : 0.10),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: dark
                        ? Colors.white.withOpacity(0.78)
                        : const Color(0xFF334155),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 3),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: dark
                        ? Colors.white.withOpacity(0.6)
                        : const Color(0xFF334155),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SoftText extends StatelessWidget {
  const _SoftText({required this.text, this.strong = false});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(maxWidth: 540),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: strong
            ? (dark
                ? const Color(0xFF0A1526).withOpacity(0.93)
                : Colors.white.withOpacity(0.95))
            : (dark
                ? Colors.white.withOpacity(0.06)
                : Colors.white.withOpacity(0.74)),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: strong
              ? const Color(0xFF38BDF8).withOpacity(dark ? 0.55 : 0.45)
              : (dark
                  ? Colors.white.withOpacity(0.10)
                  : Colors.black.withOpacity(0.05)),
          width: 1,
        ),
        boxShadow: strong
            ? [
                BoxShadow(
                  color:
                      const Color(0xFF38BDF8).withOpacity(dark ? 0.20 : 0.14),
                  blurRadius: 18,
                ),
              ]
            : null,
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
          color: dark
              ? Colors.white.withOpacity(strong ? 0.92 : 0.72)
              : const Color(0xFF334155),
          height: 1.25,
        ),
      ),
    );
  }
}

class _LinkPainter extends CustomPainter {
  _LinkPainter({
    required this.links,
    required this.routes,
    required this.linkProgress,
    required this.brightness,
    required this.animation,
  }) : super(repaint: animation);

  static const double _coreWidth = 5.2;
  static const double _edgeWidth = 1.8;

  final List<BubbleLink> links;
  final List<Path?> routes;

  /// Reveal progress per link (0..1); missing keys render fully.
  final Map<String, double> linkProgress;
  final Brightness brightness;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = brightness == Brightness.dark;
    for (var index = 0; index < links.length; index += 1) {
      final link = links[index];
      final path = index < routes.length ? routes[index] : null;
      if (path == null) continue;
      final reveal = (linkProgress[_linkKey(link)] ?? 1.0).clamp(0.0, 1.0);
      if (reveal <= 0.001) continue;

      final fullMetrics = path.computeMetrics().toList(growable: false);
      if (fullMetrics.isEmpty) continue;
      final fullMetric = fullMetrics.first;
      if (fullMetric.length < 4) continue;

      // New links grow from source to target.
      late final Path visiblePath;
      late final ui.PathMetric metric;
      if (reveal < 0.999) {
        final cut = fullMetric.length * reveal;
        if (cut < 2) continue;
        visiblePath = fullMetric.extractPath(0, cut);
        final visibleMetrics =
            visiblePath.computeMetrics().toList(growable: false);
        if (visibleMetrics.isEmpty || visibleMetrics.first.length < 2) continue;
        metric = visibleMetrics.first;
      } else {
        visiblePath = path;
        metric = fullMetric;
      }

      final mode = BubbleMediaMode.normalize(link.mode);
      final colors = BubblePalette.linkColors(mode, brightness);
      final both = mode == BubbleMediaMode.both;
      final startTangent = metric.getTangentForOffset(0);
      final endTangent = metric.getTangentForOffset(metric.length);
      if (startTangent == null || endTangent == null) continue;

      final midColor =
          both ? Color.lerp(colors.first, colors.last, 0.5)! : colors.first;
      final corePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _coreWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (both) {
        corePaint.shader = LinearGradient(colors: colors).createShader(
          Rect.fromPoints(startTangent.position, endTangent.position),
        );
      } else {
        corePaint.color = colors.first;
      }

      // Soft coloured halo outside the grey edge.
      canvas.drawPath(
        visiblePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = midColor.withOpacity(dark ? 0.24 : 0.16)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 11),
      );
      canvas.drawPath(
        visiblePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = midColor.withOpacity(dark ? 0.26 : 0.18)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 6),
      );

      canvas.drawPath(
        visiblePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _coreWidth + _edgeWidth * 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = BubblePalette.edgeColor.withOpacity(dark ? 0.92 : 0.97),
      );

      canvas.drawPath(visiblePath, corePaint);

      // Moving `<` chevrons fit inside the core; there is no terminal arrowhead.
      final phase = (animation.value +
              (_stableHash('${link.fromId}|${link.toId}') % 1000) / 1000.0) %
          1.0;
      final count = metric.length > 320 ? 3 : 2;
      for (var i = 0; i < count; i += 1) {
        final t = 0.16 + ((phase + i / count) % 1.0) * 0.68;
        final tangent = metric.getTangentForOffset(metric.length * t);
        if (tangent == null) continue;
        _drawInlineChevron(
          canvas,
          tangent.position,
          tangent.vector,
          BubblePalette.linkArrowColor,
        );
      }
    }
  }

  void _drawInlineChevron(
    Canvas canvas,
    Offset apex,
    Offset direction,
    Color color,
  ) {
    final length = direction.distance;
    if (length < 0.001) return;
    final forward = direction / length;
    final side = Offset(-forward.dy, forward.dx);
    const size = 4.6;
    const spread = 1.8;
    final back = apex - forward * size;
    final path = Path()
      ..moveTo(back.dx - side.dx * spread, back.dy - side.dy * spread)
      ..lineTo(apex.dx, apex.dy)
      ..lineTo(back.dx + side.dx * spread, back.dy + side.dy * spread);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _LinkPainter oldDelegate) =>
      oldDelegate.links != links ||
      oldDelegate.routes != routes ||
      oldDelegate.brightness != brightness ||
      !mapEquals(oldDelegate.linkProgress, linkProgress);
}

String _linkKey(BubbleLink link) =>
    '${link.fromId}>${link.toId}:${BubbleMediaMode.normalize(link.mode)}';

int _stableHash(String value) {
  var hash = 0x811C9DC5;
  for (final code in value.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash;
}
