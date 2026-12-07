import 'dart:convert';
import 'dart:io';
import '../../core/contracts.dart';
import '../domain/sigil_key.dart';
import 'demo_sigil_verifier.dart';

/// Demo-only app-private record; not secure storage or identity.
/// Single instance injected by CORE. All operations serialized, including reads.
final class DemoSigilFileStore implements DemoSigilStore {
  DemoSigilFileStore(this.directory, {this.config = const MirrorConfig()});
  final DemoDirectoryProvider directory;
  final MirrorConfig config;
  Future<void> _tail = Future<void>.value();
  static const _unavailable = DemoStoreResult(DemoStoreStatus.unavailable);
  static const _malformed = DemoStoreResult(DemoStoreStatus.malformed);
  static const _absent = DemoStoreResult(DemoStoreStatus.absent);

  Future<DemoStoreResult> _queue(Future<DemoStoreResult> Function() action) {
    final result = _tail.then((_) async {
      try { return await action(); } catch (_) { return _unavailable; }
    });
    _tail = result.then<void>((_) {});
    return result;
  }

  Future<File?> _file() async {
    final path = await directory.directoryPath();
    if (path == null || path.isEmpty) return null;
    return File(path + Platform.pathSeparator + 'demo_sigil_v1.json');
  }

  Future<DemoStoreResult> _read(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return _absent;
    if (type != FileSystemEntityType.file) return _unavailable;
    // Bounded input for the small demo record.
    if (await file.length() > 4096) return _malformed;
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is! Map<String, dynamic> || data['schemaVersion'] is! int) {
        return _malformed;
      }
      if (data['schemaVersion'] != 1) {
        return const DemoStoreResult(DemoStoreStatus.unsupported);
      }
      if (data['demoProfileId'] != syntheticDemoProfileId ||
          data['strokes'] is! List) return _malformed;
      final strokes = <List<int>>[];
      for (final stroke in data['strokes'] as List) {
        if (stroke is! List || stroke.any((v) => v is! int)) return _malformed;
        strokes.add(stroke.cast<int>().toList());
      }
      final key = SigilKey(strokes);
      return validSigil(key, config)
          ? DemoStoreResult(DemoStoreStatus.valid, key: key) : _malformed;
    } on FormatException {
      return _malformed;
    }
  }

  @override
  Future<DemoStoreResult> read() => _queue(() async {
    final file = await _file();
    return file == null ? _unavailable : await _read(file);
  });

  @override
  Future<DemoStoreResult> persist(SigilKey key) => _queue(() async {
    if (!validSigil(key, config)) return _malformed;
    final file = await _file();
    if (file == null) return _unavailable;
    final before = await _read(file);
    // Existing or damaged records require explicit reset before enrollment.
    if (before.status != DemoStoreStatus.absent) return _unavailable;
    final temp = File(file.path + '.tmp');
    try {
      await temp.writeAsString(jsonEncode({
        'schemaVersion': key.schemaVersion,
        'demoProfileId': syntheticDemoProfileId,
        'strokes': key.strokes,
      }), flush: true);
      await temp.rename(file.path); // same directory; no partial target
      return await _read(file);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  });

  @override
  Future<DemoStoreResult> reset() => _queue(() async {
    final file = await _file();
    if (file == null) return _unavailable;
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.file) {
      await file.delete();
    } else if (type != FileSystemEntityType.notFound) {
      return _unavailable;
    }
    final temp = File(file.path + '.tmp');
    if (await temp.exists()) await temp.delete();
    return _read(file);
  });
}
