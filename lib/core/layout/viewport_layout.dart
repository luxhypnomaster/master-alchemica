import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import '../contracts.dart';

DemoViewport viewportFor(BoxConstraints constraints, MediaQueryData media) {
  final width = constraints.maxWidth;
  final height = constraints.maxHeight;
  final scale = media.textScaler.scale(16) / 16;
  final reserve = math.min(height / 3, math.max(48.0, 32.0 * scale));
  final safe = media.padding;
  return DemoViewport(
    width: width, height: height,
    safeInsets: ViewportInsets(safe.left, safe.top, safe.right, safe.bottom),
    header: ViewportRect(0, 0, width, reserve),
    footer: ViewportRect(0, height - reserve, width, reserve),
    orientation: width > height
        ? ViewportOrientation.landscape : ViewportOrientation.portrait,
    textScale: scale,
    reducedMotion: media.disableAnimations || media.accessibleNavigation,
    geometryRevision: 0, // Controller owns the revision.
  );
}
