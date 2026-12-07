import '../../core/contracts.dart';

/// Validation and equality for the B0 value type. No normalization.
bool validSigil(SigilKey key, MirrorConfig config) {
  if (key.schemaVersion != 1 || key.strokes.isEmpty ||
      key.strokes.length > config.maxStrokes) return false;
  final distinct = <int>{};
  var total = 0;
  for (final stroke in key.strokes) {
    if (stroke.isEmpty || stroke.length > config.maxNodesPerStroke) return false;
    total += stroke.length;
    if (total > config.maxNodes) return false;
    for (final id in stroke) {
      if (id < 0 || id > 9) return false;
      distinct.add(id);
    }
  }
  return distinct.length >= config.minDistinctNodes;
}

bool equalSigil(SigilKey a, SigilKey b) {
  if (a.schemaVersion != b.schemaVersion || a.strokes.length != b.strokes.length) {
    return false;
  }
  for (var i = 0; i < a.strokes.length; i++) {
    final x = a.strokes[i], y = b.strokes[i];
    if (x.length != y.length) return false;
    for (var j = 0; j < x.length; j++) {
      if (x[j] != y[j]) return false;
    }
  }
  return true;
}
