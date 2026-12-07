import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/mirror/data/demo_sigil_file_store.dart';
import 'package:master_alchemist_pro/mirror/domain/sigil_key.dart';

class TestDirectory implements DemoDirectoryProvider {
  TestDirectory(this.path);
  final String? path;
  @override
  Future<String?> directoryPath() async => path;
}

void main() {
  test('MIR-T07 roundtrip, restart, no implicit overwrite, reset', () async {
    final dir=await Directory.systemTemp.createTemp('sigil_demo_test_');
    addTearDown(()=>dir.delete(recursive:true));
    final store=DemoSigilFileStore(TestDirectory(dir.path));
    expect((await store.read()).status,DemoStoreStatus.absent);
    final key=SigilKey([[1,2],[0]]);
    final result=await store.persist(key);
    expect(result.status,DemoStoreStatus.valid);
    expect(equalSigil(result.key!,key),isTrue);
    final reopened=DemoSigilFileStore(TestDirectory(dir.path));
    expect(equalSigil((await reopened.read()).key!,key),isTrue);
    expect((await reopened.persist(SigilKey([[2,3]]))).status,DemoStoreStatus.unavailable);
    expect(equalSigil((await reopened.read()).key!,key),isTrue);
    expect((await reopened.reset()).status,DemoStoreStatus.absent);
  });
  test('MIR-T08 malformed and unsupported schema, unavailable', () async {
    final dir=await Directory.systemTemp.createTemp('sigil_demo_test_');
    addTearDown(()=>dir.delete(recursive:true));
    final store=DemoSigilFileStore(TestDirectory(dir.path));
    final file=File(dir.path+Platform.pathSeparator+'demo_sigil_v1.json');
    await file.writeAsString('{');
    expect((await store.read()).status,DemoStoreStatus.malformed);
    await file.writeAsString('{"schemaVersion":2}');
    expect((await store.read()).status,DemoStoreStatus.unsupported);
    expect((await store.persist(SigilKey([[1,2]]))).status,DemoStoreStatus.unavailable);
    expect((await store.reset()).status,DemoStoreStatus.absent);
    expect((await DemoSigilFileStore(TestDirectory(null)).read()).status,DemoStoreStatus.unavailable);
  });
}
