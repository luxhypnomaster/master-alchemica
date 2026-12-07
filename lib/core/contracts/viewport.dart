enum ViewportOrientation { portrait, landscape }

final class ViewportInsets {
  const ViewportInsets(this.left, this.top, this.right, this.bottom);
  final double left, top, right, bottom;
}

final class ViewportRect {
  const ViewportRect(this.left, this.top, this.width, this.height);
  final double left, top, width, height;
  bool sameAs(ViewportRect other) =>
      left == other.left && top == other.top &&
      width == other.width && height == other.height;
}

/// Coordinates are local to the already safe-area-adjusted surface.
/// safeInsets is informational; do not subtract it again.
final class DemoViewport {
  const DemoViewport({
    required this.width, required this.height, required this.safeInsets,
    required this.header, required this.footer, required this.orientation,
    required this.textScale, required this.reducedMotion,
    required this.geometryRevision,
  });
  final double width, height;
  final ViewportInsets safeInsets;
  final ViewportRect header, footer;
  final ViewportOrientation orientation;
  final double textScale;
  final bool reducedMotion;
  final int geometryRevision;
  bool get expanded => width >= 600;
  bool sameGeometry(DemoViewport other) =>
      width == other.width && height == other.height &&
      orientation == other.orientation &&
      safeInsets.left == other.safeInsets.left &&
      safeInsets.top == other.safeInsets.top &&
      safeInsets.right == other.safeInsets.right &&
      safeInsets.bottom == other.safeInsets.bottom &&
      header.sameAs(other.header) && footer.sameAs(other.footer);
  DemoViewport withRevision(int revision) => DemoViewport(
    width: width, height: height, safeInsets: safeInsets,
    header: header, footer: footer, orientation: orientation,
    textScale: textScale, reducedMotion: reducedMotion,
    geometryRevision: revision,
  );
}
