import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/mirror/domain/matrix_geometry.dart';
import 'package:master_alchemist_pro/mirror/domain/stroke_tracker.dart';
import 'support.dart';

void main() {
  const config = MirrorConfig();
  test('MIR-T02 ten nodes, circle, reserved area and non-overlap', () {
    for (final view in [viewport(), viewport(width:900,height:500)]) {
      final g = MatrixGeometry.forViewport(view,config);
      expect(g.enabled, isTrue);
      expect(g.centers.length,10);
      expect(g.centers[1].x,closeTo(g.centers[0].x,1e-8));
      expect(g.centers[1].y,lessThan(g.centers[0].y));
      for (var i=0;i<10;i++) {
        final a=g.centers[i];
        expect(a.y-g.hitRadius,greaterThanOrEqualTo(g.top));
        expect(a.y+g.hitRadius,lessThanOrEqualTo(g.bottom));
        if(i>0) expect(math.sqrt(a.distanceSquared(g.centers[0])),closeTo(g.radius,1e-7));
        for(var j=i+1;j<10;j++) {
          expect(math.sqrt(a.distanceSquared(g.centers[j])),
              greaterThan(2*(g.hitRadius+g.margin)));
        }
      }
    }
    expect(MatrixGeometry.forViewport(viewport(width:200),config).enabled,isFalse);
  });
  test('MIR-T02/T05 fast crossing, stationary and re-entry', () {
    final g=MatrixGeometry.forViewport(viewport(),config);
    final tracker=StrokeTracker(g);
    final one=g.centers[1], zero=g.centers[0];
    final below=MatrixPoint(zero.x,zero.y+g.radius*.55);
    expect(tracker.sample(one),[1]);
    expect(tracker.sample(one),isEmpty);
    expect(tracker.sample(below),[0]);
    expect(tracker.sample(one),[0,1]);
    tracker.reset();
    expect(tracker.sample(one),[1]);
    expect(tracker.sample(MatrixPoint(one.x+g.hitRadius+g.margin/2,one.y)),isEmpty);
    expect(tracker.sample(one),isEmpty);
  });
  test('MIR-T05 tangency, point and miss', () {
    const center=MatrixPoint(0,0);
    expect(StrokeTracker.firstHit(const MatrixPoint(-2,1),const MatrixPoint(2,1),center,1),.5);
    expect(StrokeTracker.firstHit(center,center,center,1),0);
    expect(StrokeTracker.firstHit(const MatrixPoint(-2,2),const MatrixPoint(2,2),center,1),isNull);
  });
}
