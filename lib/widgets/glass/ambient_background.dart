import 'dart:ui';

import 'package:flutter/material.dart';

/// A soft backdrop of large, heavily-blurred color blobs, meant to sit
/// behind [GlassSurface]/[GlassCard] content so their frosted blur has
/// something gentle and varied to read instead of a flat color.
///
/// Self-contained and project-agnostic - pass your own palette via [colors]
/// and [baseColor]. Blob positions are a deterministic function of their
/// index (not random), so layout is stable across rebuilds and tests.
class AmbientBackground extends StatelessWidget {
  final List<Color> colors;
  final Color baseColor;
  final Widget? child;
  final double blurSigma;

  const AmbientBackground({
    super.key,
    required this.colors,
    required this.baseColor,
    this.child,
    this.blurSigma = 70,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: baseColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < colors.length; i++)
            Positioned(
              top: i.isEven ? -60.0 - i * 50 : null,
              bottom: i.isOdd ? -60.0 - i * 50 : null,
              left: i % 3 == 0 ? -50.0 - i * 40 : null,
              right: i % 3 != 0 ? -50.0 - i * 40 : null,
              child: _Blob(
                color: colors[i],
                size: 280 + i * 70.0,
                blurSigma: blurSigma,
              ),
            ),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  final Color color;
  final double size;
  final double blurSigma;

  const _Blob({
    required this.color,
    required this.size,
    required this.blurSigma,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
      ),
    );
  }
}
