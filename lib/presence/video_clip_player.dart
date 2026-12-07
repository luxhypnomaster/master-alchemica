import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'clip_catalog.dart';
import 'clip_player.dart';

/// Local asset only. Serialize disposal and creation of native controllers.
/// No network, looping, audio track or audio-focus request in this adapter.
final class VideoClipPlayer extends ChangeNotifier implements ClipPlayerPort {
  VideoPlayerController? _controller;
  VideoPlayerController? _visible;
  Completer<PlaybackResult>? _pending;
  Future<void> _tail = Future<void>.value();
  int _generation = 0;
  bool _disposed = false;
  VideoPlayerController? get visibleController => _visible;

  void _notify() { if (!_disposed) notifyListeners(); }

  @override
  Future<bool> verifyStill(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(
          data.offsetInBytes, data.lengthInBytes));
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
        return true;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return false;
    }
  }

  void _complete(Completer<PlaybackResult> c, PlaybackResult result) {
    if (!c.isCompleted) c.complete(result);
  }

  Future<void> _release() async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      try { await old.dispose(); } catch (_) { /* no retry loop */ }
    }
  }

  @override
  Future<PlaybackResult> play(ClipVariant variant) {
    if (_disposed) return Future.value(PlaybackResult.cancelled);
    stop();
    final generation = _generation;
    final result = Completer<PlaybackResult>();
    _pending = result;
    bool live() => !_disposed && generation == _generation && !result.isCompleted;
    _tail = _tail.then((_) async {
      await _release();
      if (!live()) return;
      try {
        final controller = VideoPlayerController.asset(variant.asset,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
        _controller = controller;
        await controller.initialize();
        if (!live()) { await _release(); return; }
        if (controller.value.duration <= Duration.zero ||
            controller.value.hasError) {
          _complete(result, PlaybackResult.failed);
          await _release();
          return;
        }
        await controller.setLooping(false);
        if (!live()) { await _release(); return; }
        await controller.setVolume(0);
        if (!live()) { await _release(); return; }
        controller.addListener(() {
          if (!live()) return;
          final value = controller.value;
          if (value.hasError) {
            _complete(result, PlaybackResult.failed);
          } else if (value.isCompleted) {
            _complete(result, PlaybackResult.completed);
          } else if (value.position > Duration.zero && _visible == null) {
            _visible = controller;
            _notify();
          }
        });
        await controller.play();
        // Keep start still visible until a positive playback position arrives.
      } catch (_) {
        _complete(result, PlaybackResult.failed);
        await _release();
      }
    });
    return result.future;
  }

  @override
  void stop() {
    _generation++;
    final old = _pending;
    _pending = null;
    if (old != null) _complete(old, PlaybackResult.cancelled);
    _visible = null;
    _notify();
    _tail = _tail.then((_) => _release());
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    stop();
    super.dispose();
  }
}
