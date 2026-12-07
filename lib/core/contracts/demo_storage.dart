/// A synthetic demo value, never a real credential or a scene-event payload.
final class SigilKey {
  SigilKey(Iterable<Iterable<int>> strokes, {this.schemaVersion = 1})
    : strokes = List<List<int>>.unmodifiable(
        strokes.map((stroke) => List<int>.unmodifiable(stroke)));
  final int schemaVersion;
  final List<List<int>> strokes;
}

enum DemoStoreStatus { absent, valid, malformed, unsupported, unavailable }

final class DemoStoreResult {
  const DemoStoreResult(this.status, {this.key})
    : assert((status == DemoStoreStatus.valid) == (key != null));
  final DemoStoreStatus status;
  final SigilKey? key;
}

/// SIGIL owns serialized IO, atomic persist/readback, schema validation and reset.
/// Successful persist returns actual readback (valid); successful reset returns absent.
abstract interface class DemoSigilStore {
  Future<DemoStoreResult> read();
  Future<DemoStoreResult> persist(SigilKey key);
  Future<DemoStoreResult> reset();
}

/// CORE supplies only an app-private directory; unavailable returns null.
abstract interface class DemoDirectoryProvider {
  Future<String?> directoryPath();
}
