import 'dart:math' as math;
import 'matrix_geometry.dart';

/// Continuous sampled trajectory, not intersections of rendered chords.
final class StrokeTracker {
  StrokeTracker(this.geometry);
  final MatrixGeometry geometry;
  final _armed = List<bool>.filled(10, true);
  MatrixPoint? _last;

  void reset() {
    _last = null;
    _armed.fillRange(0, 10, true);
  }

  List<int> sample(MatrixPoint next) {
    if (!geometry.enabled || !next.x.isFinite || !next.y.isFinite) return const [];
    final from = _last ?? next;
    _last = next;
    final r = geometry.hitRadius;
    final outer = r + geometry.margin;
    final hits = <(double, int)>[];
    for (var id = 0; id < 10; id++) {
      final center = geometry.centers[id];
      if (!_armed[id] && from.distanceSquared(center) > outer * outer) {
        _armed[id] = true;
      }
      if (_armed[id]) {
        final t = firstHit(from, next, center, r);
        if (t != null) {
          hits.add((t, id));
          _armed[id] = false;
        }
      }
      // A straight segment starting inside the outer disk cannot leave it
      // and then re-enter it; a later sampled segment may re-enter.
      if (next.distanceSquared(center) > outer * outer) _armed[id] = true;
    }
    hits.sort((a, b) {
      final order = a.$1.compareTo(b.$1);
      return order == 0 ? a.$2.compareTo(b.$2) : order;
    });
    return hits.map((h) => h.$2).toList(growable: false);
  }

  static double? firstHit(MatrixPoint a, MatrixPoint b, MatrixPoint c, double r) {
    final x = a.x - c.x, y = a.y - c.y;
    final dx = b.x - a.x, dy = b.y - a.y;
    final offset = x*x + y*y - r*r;
    if (offset <= 0) return 0;
    final len = dx*dx + dy*dy;
    if (len == 0) return null;
    final dot = x*dx + y*dy;
    final disc = dot*dot - len*offset;
    if (disc < 0) return null;
    final t = (-dot - math.sqrt(disc)) / len;
    return t >= 0 && t <= 1 ? t : null;
  }
}
