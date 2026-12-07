import 'clip_catalog.dart';

enum PlaybackResult { completed, unavailable, failed, cancelled }

/// A completion is actual media completion, not a duration-based simulation.
/// stop invalidates the current operation immediately; late results are ignored.
abstract interface class ClipPlayerPort {
  Future<PlaybackResult> play(ClipVariant variant);
  Future<bool> verifyStill(String asset);
  void stop();
  void dispose();
}
