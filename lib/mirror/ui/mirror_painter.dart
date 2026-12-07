import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../domain/attempt_controller.dart';
import '../domain/matrix_geometry.dart';

/// Synthetic procedural condensation only; final art is an integration asset.
/// No bitmap history or pointer-sample accumulation.
final class MirrorPainter extends CustomPainter {
  MirrorPainter({
    required this.geometry, required this.strokes, required this.activeStroke,
    required this.preview, required this.phase, required this.animation,
    required this.drawingEnabled,
  }) : super(repaint: animation);
  final MatrixGeometry geometry;
  final List<List<int>> strokes;
  final List<int>? activeStroke;
  final MatrixPoint? preview;
  final MirrorLocalPhase phase;
  final Animation<double> animation;
  final bool drawingEnabled;

  static const _colors = <Color>[
    Color(0xFFE0D2FF), Color(0xFFD8B8FF), Color(0xFFFFB6D7),
    Color(0xFFFFCFAB), Color(0xFFF6E6AB), Color(0xFFC9EDAE),
    Color(0xFFA8E9D1), Color(0xFFA9DDF7), Color(0xFFB4C7FF),
    Color(0xFFCEC0F8),
  ];

  Offset _node(int id) {
    final p = geometry.centers[id];
    return Offset(p.x, p.y);
  }

  void _drawStrokes(Canvas canvas, Paint paint, {bool includePreview = false}) {
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(_node(stroke.first), paint.strokeWidth / 2,
            Paint()..color = paint.color..blendMode = paint.blendMode);
        continue;
      }
      final path = Path()..moveTo(_node(stroke.first).dx, _node(stroke.first).dy);
      for (final id in stroke.skip(1)) {
        final p = _node(id);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
    final current = activeStroke, end = preview;
    if (includePreview && current != null && current.isNotEmpty && end != null) {
      canvas.drawLine(_node(current.last), Offset(end.x, end.y), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final progress = animation.value.clamp(0.0, 1.0).toDouble();
    final strength = phase == MirrorLocalPhase.refog ? 1 - progress : 1.0;
    final glow = phase == MirrorLocalPhase.glow ? 1 + progress : 1.0;
    final area = Offset.zero & size;
    canvas.saveLayer(area, Paint());
    canvas.drawRect(area, Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xB7484C57), Color(0xA72A2D35), Color(0xA0454853)],
    ).createShader(area));
    // Fixed tiny droplets, bounded and stable between frames.
    final fog = Paint()..color = const Color(0x237D8293);
    const step = 11.0;
    for (var y = step; y < size.height; y += step) {
      for (var x = step; x < size.width; x += step) {
        final seed = (x.toInt() * 37 + y.toInt() * 19) % 17;
        canvas.drawCircle(Offset(x + seed % 3, y + seed % 5),
            .4 + seed / 24, fog);
      }
    }
    if (geometry.enabled && strength > 0) {
      _drawStrokes(canvas, Paint()
        ..color = Colors.white.withValues(alpha: .88 * strength)
        ..blendMode = BlendMode.dstOut
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = math.min(28, geometry.hitRadius * .8).toDouble(),
        includePreview: true);
    }
    canvas.restore();
    if (!geometry.enabled) return;
    if (strength > 0) {
      _drawStrokes(canvas, Paint()
        ..color = const Color(0xFFBA88FF).withValues(alpha: .30 * strength)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 9 * glow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        includePreview: true);
      _drawStrokes(canvas, Paint()
        ..color = const Color(0xFFF3DCFF).withValues(alpha: .93 * strength)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.4 * glow,
        includePreview: true);
    }
    for (var id = 0; id < 10; id++) {
      final point = _node(id);
      final radius = math.min(18.0, geometry.hitRadius * .63);
      final color = _colors[id].withValues(alpha: drawingEnabled ? 1 : .65);
      canvas.drawCircle(point, radius, Paint()..color = const Color(0x9B0A0B10));
      canvas.drawCircle(point, radius, Paint()
        ..style = PaintingStyle.stroke..strokeWidth = 1..color = color);
      final label = TextPainter(
        text: TextSpan(text: '$id', style: TextStyle(
          fontSize: radius * 1.18, fontWeight: FontWeight.w600, color: color)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, point - Offset(label.width / 2, label.height / 2));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant MirrorPainter oldDelegate) => true;
}
