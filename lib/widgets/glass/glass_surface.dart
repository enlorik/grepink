import 'dart:ui';

import 'package:flutter/material.dart';

/// A reusable frosted-glass material surface: a blurred, translucent panel
/// with a soft rim-light border and a gentle ambient shadow.
///
/// Self-contained and project-agnostic - it takes only plain Flutter types
/// (colors, doubles, widgets), so it can be lifted into other codebases
/// without modification. It needs real content behind it (an image, a
/// gradient, other widgets) to blur; see [AmbientBackground] for a simple,
/// non-photographic option that still gives the blur something to read.
class GlassSurface extends StatelessWidget {
  final Widget? child;

  /// Backdrop blur strength. Higher reads "frostier"; 0 disables the blur
  /// entirely (useful for `prefers-reduced-transparency`-style fallbacks or
  /// platforms where BackdropFilter is expensive).
  final double blurSigma;
  final double borderRadius;

  /// Base color of the frosted fill. Tint it with the app's own palette so
  /// the glass reads as "this app's material," not a generic effect.
  final Color tintColor;

  /// Opacity of [tintColor] at the fill's lightest corner; the opposite
  /// corner is drawn a little more transparent to suggest depth.
  final double tintOpacity;

  /// Color of the 1px rim highlight traced around the surface.
  final Color rimColor;
  final double rimWidth;
  final double rimOpacity;
  final List<BoxShadow>? shadows;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry tintBegin;
  final AlignmentGeometry tintEnd;

  const GlassSurface({
    super.key,
    this.child,
    this.blurSigma = 22,
    this.borderRadius = 24,
    this.tintColor = Colors.white,
    this.tintOpacity = 0.30,
    this.rimColor = Colors.white,
    this.rimWidth = 1.2,
    this.rimOpacity = 0.55,
    this.shadows,
    this.padding,
    this.tintBegin = Alignment.topLeft,
    this.tintEnd = Alignment.bottomRight,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final fill = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: tintBegin,
          end: tintEnd,
          colors: [
            tintColor.withValues(alpha: (tintOpacity + 0.10).clamp(0, 1)),
            tintColor.withValues(alpha: (tintOpacity - 0.08).clamp(0, 1)),
          ],
        ),
        border: Border.all(
          color: rimColor.withValues(alpha: rimOpacity),
          width: rimWidth,
        ),
        boxShadow: shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 24,
                offset: const Offset(0, 10),
                spreadRadius: -6,
              ),
            ],
      ),
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );

    if (blurSigma <= 0) {
      return ClipRRect(borderRadius: radius, child: fill);
    }
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: fill,
      ),
    );
  }
}

/// A Card-shaped convenience wrapper around [GlassSurface], matching
/// Material's `Card` ergonomics (margin, padded child, optional tap ripple)
/// so it drops in wherever a `Card` or a plain decorated `Container` is used
/// as a panel today.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double blurSigma;
  final Color tintColor;
  final double tintOpacity;
  final Color rimColor;
  final double rimOpacity;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const GlassCard({
    super.key,
    required this.child,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 24,
    this.blurSigma = 22,
    this.tintColor = Colors.white,
    this.tintOpacity = 0.30,
    this.rimColor = Colors.white,
    this.rimOpacity = 0.55,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null || onLongPress != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: content,
        ),
      );
    }
    return Padding(
      padding: margin,
      child: GlassSurface(
        blurSigma: blurSigma,
        borderRadius: borderRadius,
        tintColor: tintColor,
        tintOpacity: tintOpacity,
        rimColor: rimColor,
        rimOpacity: rimOpacity,
        child: content,
      ),
    );
  }
}
