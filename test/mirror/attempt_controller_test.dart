import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/mirror/domain/attempt_controller.dart';
import 'package:master_alchemist_pro/mirror/domain/sigil_key.dart';
import 'support.dart';

void main() {
  test('MIR-T03/T06 three strokes, no up-submit, full finish once after glow', () async {
    final h=Harness(key:SigilKey([[1,2],[4,5],[7,8]]));
    addTearDown(h.dispose);
    await flushIo();
    h.stroke([1,2]); h.stroke([4,5]); h.stroke([7,8]);
    expect(h.controller.visibleStrokes,[[1,2],[4,5],[7,8]]);
    expect(h.accepted,isEmpty);
    h.controller.finish(); h.controller.finish();
    await flushIo();
    expect(h.controller.phase,MirrorLocalPhase.glow);
    expect(h.accepted,isEmpty);
    h.clock.advance(const Duration(milliseconds:449));
    expect(h.accepted,isEmpty);
    h.clock.advance(const Duration(milliseconds:1));
    expect(h.accepted.length,1);
    expect(h.accepted.single.epoch,1);
    h.controller.finish();
    expect(h.accepted.length,1);
  });
  test('MIR-T04/T08 wrong direction and prefix rejected', () async {
    final h=Harness(key:SigilKey([[1,2],[4,5]]));
    addTearDown(h.dispose);
    await flushIo();
    h.stroke([2,1]); h.stroke([4,5]); h.controller.finish();
    await flushIo();
    expect(h.controller.phase,MirrorLocalPhase.rejected);
    h.clock.advance(const Duration(milliseconds:1550));
    h.stroke([1,2]); h.controller.finish();
    await flushIo();
    expect(h.accepted,isEmpty);
    expect(h.controller.phase,MirrorLocalPhase.rejected);
  });
  test('MIR-T07 enrollment double match, mismatch, verify and reset', () async {
    final h=Harness();
    addTearDown(h.dispose);
    await flushIo();
    h.controller.beginEnrollment();
    h.stroke([1,2]); h.controller.finish();
    h.clock.advance(const Duration(milliseconds:900));
    expect(h.controller.enrollment,EnrollmentStep.confirm);
    h.stroke([2,1]); h.controller.finish();
    h.clock.advance(const Duration(milliseconds:1550));
    expect(h.store.writes,0);
    h.stroke([1,2]); h.controller.finish();
    await flushIo();
    h.clock.advance(const Duration(milliseconds:900));
    expect(h.store.writes,1);
    expect(equalSigil(h.store.key!,SigilKey([[1,2]])),isTrue);
    expect(h.accepted,isEmpty);
    h.stroke([1,2]); h.controller.finish();
    await flushIo();
    h.clock.advance(const Duration(milliseconds:450));
    expect(h.accepted.length,1);
    h.controller.cancel(1,RelockReason.explicit);
    h.controller.enterLocked(2); h.controller.setInputEnabled(true);
    await flushIo();
    h.controller.resetConfirmed();
    await flushIo();
    expect(h.store.key,isNull);
    expect(h.controller.canRegister,isTrue);
  });
  test('MIR-T09 deadline wins finish and old pointer cannot restart', () async {
    final h=Harness(key:SigilKey([[1,2]]));
    addTearDown(h.dispose);
    await flushIo();
    h.controller.pointerDown(1,h.node(1));
    h.controller.pointerMove(1,h.node(2));
    h.clock.time=const Duration(seconds:20);
    h.controller.pointerUp(1,h.node(2));
    h.controller.finish();
    expect(h.controller.phase,MirrorLocalPhase.refog);
    h.clock.advance(const Duration(milliseconds:900));
    h.controller.pointerMove(1,h.node(3));
    expect(h.controller.hasAttempt,isFalse);
    expect(h.accepted,isEmpty);
    expect(h.clock.pending,0);
  });
  test('MIR-T09 idle rearm, absolute timeout, bounded strokes', () async {
    final h=Harness(key:SigilKey([[1,2]]));
    addTearDown(h.dispose);
    await flushIo();
    h.stroke([1]);
    for(var i=1;i<=6;i++){
      h.clock.advance(const Duration(seconds:19));
      h.stroke([i%2+1],i+1);
    }
    h.clock.advance(const Duration(seconds:6));
    expect(h.controller.phase,MirrorLocalPhase.refog);
    h.clock.advance(const Duration(milliseconds:900));
    for(var i=0;i<33;i++) { h.stroke([i%2+1],i+10); }
    expect(h.controller.phase,MirrorLocalPhase.refog);
    expect(h.controller.hasAttempt,isFalse);
    expect(h.accepted,isEmpty);
  });
  test('MIR-T12 additional contact and stale async result', () async {
    final h=Harness(key:SigilKey([[1,2]]));
    addTearDown(h.dispose);
    await flushIo();
    h.controller.pointerDown(1,h.node(1));
    h.controller.rejectAdditionalPointer(2);
    expect(h.controller.phase,MirrorLocalPhase.refog);
    h.clock.advance(const Duration(milliseconds:900));
    final delayed=Completer<DemoStoreResult>();
    h.store.delayedRead=delayed;
    h.stroke([1,2]); h.controller.finish();
    h.controller.cancel(1,RelockReason.background);
    h.controller.enterLocked(2); h.controller.setInputEnabled(true);
    expect(h.controller.busy,isTrue);
    h.store.delayedRead=null;
    delayed.complete(h.store.result);
    await flushIo();
    h.clock.advance(const Duration(seconds:3));
    expect(h.accepted,isEmpty);
    expect(h.controller.phase,MirrorLocalPhase.locked);
    expect(h.controller.busy,isFalse);
  });
  test('MIR-T07/T12 late persist cannot unlock or race reset', () async {
    final h=Harness();
    addTearDown(h.dispose);
    await flushIo();
    h.controller.beginEnrollment();
    h.stroke([1,2]); h.controller.finish();
    h.clock.advance(const Duration(milliseconds:900));
    final delayed=Completer<DemoStoreResult>();
    h.store.delayedPersist=delayed;
    h.stroke([1,2]); h.controller.finish();
    h.clock.advance(const Duration(seconds:2));
    h.clock.advance(const Duration(milliseconds:1550));
    expect(h.controller.busy,isTrue);
    h.controller.resetConfirmed();
    expect(h.store.resets,0);
    h.store.key=SigilKey([[1,2]]);
    h.store.delayedPersist=null;
    delayed.complete(h.store.result);
    await flushIo();
    expect(h.controller.busy,isFalse);
    expect(h.controller.storeStatus,DemoStoreStatus.valid);
    expect(h.accepted,isEmpty);
  });
  test('MIR-T14 100 cancelled cycles leave no pending timers or input', () async {
    final h=Harness(key:SigilKey([[1,2]]));
    addTearDown(h.dispose);
    await flushIo();
    for(var i=0;i<100;i++){
      h.stroke([1,2]);
      h.controller.cancel(i+1,RelockReason.explicit);
      h.controller.enterLocked(i+2); h.controller.setInputEnabled(true);
      await flushIo();
      expect(h.controller.visibleStrokes,isEmpty);
      expect(h.controller.hasPointer,isFalse);
      expect(h.clock.pending,0);
    }
    expect(h.accepted,isEmpty);
  });
}
