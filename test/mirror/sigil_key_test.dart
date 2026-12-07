import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/mirror/domain/sigil_key.dart';
import 'package:master_alchemist_pro/mirror/data/demo_sigil_verifier.dart';

void main() {
  const config = MirrorConfig();
  test('MIR-T04 exact order, direction, break and repeats', () {
    final key = SigilKey([[1,2],[4,5]]);
    expect(equalSigil(key, SigilKey([[1,2],[4,5]])), isTrue);
    for (final other in [
      SigilKey([[4,5],[1,2]]), SigilKey([[2,1],[4,5]]),
      SigilKey([[1,2,4,5]]), SigilKey([[1,2,2],[4,5]]),
      SigilKey([[1,2],[4,5]], schemaVersion: 2),
    ]) {
      expect(equalSigil(key, other), isFalse);
    }
    final raw = [[1,2]];
    final copy = SigilKey(raw);
    raw.first[0] = 9;
    expect(copy.strokes.first.first, 1);
    expect(() => copy.strokes.first.add(3), throwsUnsupportedError);
  });
  test('MIR-T06/T09 full validation and limits', () {
    expect(validSigil(SigilKey([[1],[2]]), config), isTrue);
    expect(validSigil(SigilKey([[1,1]]), config), isFalse);
    expect(validSigil(SigilKey([[],[1,2]]), config), isFalse);
    expect(validSigil(SigilKey([[0,10]]), config), isFalse);
    expect(validSigil(SigilKey([List.generate(128,(i)=>i%2)]), config), isTrue);
    expect(validSigil(SigilKey([List.generate(129,(i)=>i%2)]), config), isFalse);
    expect(validSigil(SigilKey(List.generate(32,(i)=>[i%2])), config), isTrue);
    expect(validSigil(SigilKey(List.generate(33,(i)=>[i%2])), config), isFalse);
  });
  test('MIR-T08 invalid store states never accept', () {
    final key = SigilKey([[1,2]]);
    for (final status in DemoStoreStatus.values.where((s)=>s != DemoStoreStatus.valid)) {
      expect(verifyDemo(key, DemoStoreResult(status), config),
          isNot(DemoVerifyOutcome.accepted));
    }
    expect(verifyDemo(key, DemoStoreResult(DemoStoreStatus.valid, key: key), config),
        DemoVerifyOutcome.accepted);
    expect(verifyDemo(SigilKey([[2,1]]), DemoStoreResult(DemoStoreStatus.valid, key:key), config),
        DemoVerifyOutcome.rejected);
  });
}
