import 'package:flutter/material.dart';
import '../domain/attempt_controller.dart';
import '../domain/matrix_geometry.dart';
import 'mirror_controls.dart';
import 'mirror_painter.dart';

class MirrorInputSurface extends StatefulWidget {
  const MirrorInputSurface({super.key, required this.controller});
  final MirrorController controller;
  @override
  State<MirrorInputSurface> createState() => _MirrorInputSurfaceState();
}

class _MirrorInputSurfaceState extends State<MirrorInputSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  MirrorLocalPhase? _lastPhase;
  MirrorController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(vsync: this, value: 1);
    c.addListener(_changed);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant MirrorInputSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, c)) {
      oldWidget.controller.removeListener(_changed);
      c.addListener(_changed);
      _lastPhase = null;
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final phase = c.phase;
    final reduced = c.viewport?.reducedMotion ?? false;
    if (reduced) {
      _animation.stop();
      _animation.value = 1;
    } else if (phase != _lastPhase) {
      final duration = switch (phase) {
        MirrorLocalPhase.refog => c.config.reFog,
        MirrorLocalPhase.glow => c.config.successGlow,
        _ => Duration.zero,
      };
      _animation.stop();
      if (duration > Duration.zero) {
        _animation.duration = duration;
        _animation.forward(from: 0);
      } else {
        _animation.value = 1;
      }
    }
    _lastPhase = phase;
  }

  void _changed() {
    if (!mounted) return;
    _syncAnimation();
    setState(() {});
  }

  MatrixPoint _point(Offset offset) => MatrixPoint(offset.dx, offset.dy);

  @override
  Widget build(BuildContext context) {
    final view = c.viewport, geometry = c.geometry;
    if (view == null || geometry == null) return const SizedBox.expand();
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => c.rejectAdditionalPointer(event.pointer),
      child: Stack(fit: StackFit.expand, children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) =>
                c.pointerDown(event.pointer, _point(event.localPosition)),
            onPointerMove: (event) =>
                c.pointerMove(event.pointer, _point(event.localPosition)),
            onPointerUp: (event) =>
                c.pointerUp(event.pointer, _point(event.localPosition)),
            onPointerCancel: (event) => c.pointerCancel(event.pointer),
            child: RepaintBoundary(
              child: CustomPaint(painter: MirrorPainter(
                geometry: geometry,
                strokes: c.visibleStrokes,
                activeStroke: c.activeStroke,
                preview: c.preview,
                phase: c.phase,
                animation: _animation,
                drawingEnabled: c.canDraw,
              )),
            ),
          ),
        ),
        Positioned(
          left: view.footer.left, top: view.footer.top,
          width: view.footer.width, height: view.footer.height,
          child: MirrorControls(controller: c),
        ),
      ]),
    );
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    _animation.dispose();
    super.dispose();
  }
}
