import 'dart:math' as math;
import '../../core/contracts.dart';

final class MatrixPoint {
  const MatrixPoint(this.x, this.y);
  final double x, y;
  double distanceSquared(MatrixPoint other) {
    final dx = x - other.x, dy = y - other.y;
    return dx * dx + dy * dy;
  }
}

/// Safe-area local coordinates; reserves are supplied by CORE.
final class MatrixGeometry {
  MatrixGeometry._(this.centers, this.radius, this.hitRadius, this.margin,
      this.enabled, this.top, this.bottom);
  final List<MatrixPoint> centers;
  final double radius, hitRadius, margin, top, bottom;
  final bool enabled;

  factory MatrixGeometry.forViewport(DemoViewport view, MirrorConfig config) {
    final top = math.max(0.0, view.header.top + view.header.height);
    final bottom = math.min(view.height, view.footer.top);
    final height = math.max(0.0, bottom - top);
    // Conservative square includes all outer hit circles and 4dp edge space.
    final half = math.max(0.0, math.min(view.width, height) / 2 - 4);
    // Solve R + min(maxFactor*R,max(minHit,factor*R)) <= half.
    var lo = 0.0, hi = half;
    double hit(double r) => math.min(config.maxHitRadiusFactor * r,
        math.max(config.minHitRadius, config.hitRadiusFactor * r));
    for (var i = 0; i < 48; i++) {
      final mid = (lo + hi) / 2;
      if (mid + hit(mid) <= half) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final r = lo, h = hit(r);
    final center = MatrixPoint(view.width / 2, (top + bottom) / 2);
    final points = <MatrixPoint>[center];
    for (var id = 1; id <= 9; id++) {
      final theta = -math.pi / 2 + (id - 1) * 2 * math.pi / 9;
      points.add(MatrixPoint(center.x + r * math.cos(theta),
          center.y + r * math.sin(theta)));
    }
    return MatrixGeometry._(List.unmodifiable(points), r, h,
        math.min(config.maxLatchMargin, config.latchMarginFactor * r),
        h >= config.minHitRadius && height > 0 && view.width > 0, top, bottom);
  }

  bool containsSurface(MatrixPoint p) => enabled && p.x.isFinite && p.y.isFinite &&
      p.y >= top && p.y <= bottom;
}
