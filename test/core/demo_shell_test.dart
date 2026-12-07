import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/app/demo_app.dart';

void main() {
  testWidgets('T01/T06: baseline remains locked at phone/tablet sizes',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    for (final size in [const Size(320,640), const Size(640,320),
      const Size(800,1200), const Size(1200,800)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const DemoApp());
      await tester.pump();
      expect(find.text('Заблокировать'), findsNothing);
      expect(find.textContaining('DEMO'), findsWidgets);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
