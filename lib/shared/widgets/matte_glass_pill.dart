import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Softly diffused glass with fine matte grain and crisp foreground content.
///
/// [frosted] false paints the same pill without reading what is behind it:
/// a plain surface plus grain. Use that over video — a backdrop blur there
/// re-reads and re-blurs the moving picture on every frame the pill is up.
class MatteGlassPill extends StatelessWidget {
  const MatteGlassPill({
    super.key,
    required this.child,
    this.surfaceColor = surface,
    this.blendMode = BlendMode.srcOver,
    this.frosted = true,
  });

  final Widget child;
  final Color surfaceColor;

  /// How a frosted pill composites its filtered backdrop; unused when not
  /// [frosted].
  final BlendMode blendMode;
  final bool frosted;

  static const surface = Color(0x38181C20);

  // Keep most of the scene's colour and brightness beneath the diffusion.
  // A light tint and fine grain soften the glass without hiding it.
  static final ui.ImageFilter _filter = ui.ImageFilter.compose(
    outer: const ColorFilter.matrix(<double>[
      0.724,
      0.250,
      0.026,
      0,
      0,
      0.074,
      0.900,
      0.026,
      0,
      0,
      0.074,
      0.250,
      0.676,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]),
    inner: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
  );

  @override
  Widget build(BuildContext context) {
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: CustomPaint(
        painter: const _MatteGrain(),
        child: Padding(padding: const EdgeInsets.all(3), child: child),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: frosted
          // Grouped: under a [BackdropGroup], pills side by side share one
          // read of what is behind them.
          ? BackdropFilter.grouped(
              filter: _filter,
              blendMode: blendMode,
              child: surface,
            )
          : surface,
    );
  }
}

/// Fixed fine grain: two batched draws, no animation or additional filter.
class _MatteGrain extends CustomPainter {
  const _MatteGrain();

  /// The grain's points for the sizes painted lately. They depend on the size
  /// alone, and a pill repaints with every frame of the bar's fade; a handful
  /// of sizes covers every pill on screen, and a resize moves through new ones.
  static final Map<Size, (List<Offset>, List<Offset>)> _recent = {};

  static (List<Offset>, List<Offset>) _pointsFor(Size size) {
    final cached = _recent.remove(size);
    final points = cached ?? _scatter(size);
    _recent[size] = points;
    if (_recent.length > 8) _recent.remove(_recent.keys.first);
    return points;
  }

  static (List<Offset>, List<Offset>) _scatter(Size size) {
    final light = <Offset>[];
    final dark = <Offset>[];
    for (int y = 0; y < size.height.ceil(); y += 3) {
      for (int x = 0; x < size.width.ceil(); x += 3) {
        final hash = ((x * 73856093) ^ (y * 19349663)) & 255;
        final point = Offset(x + (hash & 3) * 0.5, y + (hash >> 2 & 3) * 0.5);
        (hash.isEven ? light : dark).add(point);
      }
    }
    return (light, dark);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (light, dark) = _pointsFor(size);
    canvas.drawPoints(
      ui.PointMode.points,
      light,
      Paint()
        ..color = const Color(0x06FFFFFF)
        ..strokeWidth = 0.6,
    );
    canvas.drawPoints(
      ui.PointMode.points,
      dark,
      Paint()
        ..color = const Color(0x06000000)
        ..strokeWidth = 0.6,
    );
  }

  @override
  bool shouldRepaint(_MatteGrain oldDelegate) => false;
}
