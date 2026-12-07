import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/mirror/mirror_scene.dart';
import 'package:master_alchemist_pro/mirror/domain/attempt_controller.dart';
import 'package:master_alchemist_pro/mirror/ui/mirror_painter.dart';
import 'support.dart';

void main() {
  testWidgets('MIR-T02/T03/T06/T10 pointer input, painter and finish control',
      (tester) async {
    tester.view.physicalSize=const Size(400,700);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final h=Harness(key:SigilKey([[1,2],[4,5]]));
    addTearDown(h.dispose);
    await flushIo();
    await tester.pumpWidget(MaterialApp(home:Scaffold(
      body:MirrorScene(controller:h.controller))));
    Offset node(int id)=>Offset(h.node(id).x,h.node(id).y);
    final first=await tester.startGesture(node(1));
    await first.moveTo(node(2));
    await first.up();
    await tester.pump();
    expect(h.controller.visibleStrokes,[[1,2]]);
    expect(h.controller.preview,isNull);
    expect(h.accepted,isEmpty);
    final second=await tester.startGesture(node(4));
    await second.moveTo(node(5));
    await second.up();
    await tester.pump();
    expect(h.controller.visibleStrokes,[[1,2],[4,5]]);
    expect(find.byWidgetPredicate((w)=>w is CustomPaint && w.painter is MirrorPainter),
        findsOneWidget);
    await tester.tap(find.text('Готово'));
    await tester.pump();
    expect(h.controller.phase,MirrorLocalPhase.glow);
    expect(h.accepted,isEmpty);
    h.clock.advance(const Duration(milliseconds:450));
    await tester.pump(const Duration(milliseconds:450));
    expect(h.accepted.length,1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('MIR-T10 reduced motion preserves event order', () async {
    final h=Harness(key:SigilKey([[1,2]]),reduced:true);
    addTearDown(h.dispose);
    await flushIo();
    h.stroke([1,2]); h.controller.finish();
    await flushIo();
    expect(h.controller.phase,MirrorLocalPhase.glow);
    expect(h.accepted,isEmpty);
    h.clock.advance(Duration.zero);
    expect(h.accepted.length,1);
  });
}
