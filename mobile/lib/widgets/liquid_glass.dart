import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Frosted Liquid Glass surface tailored to Tenaye's ocean/slate-teal palette.
class LiquidGlassContainer extends StatelessWidget {
  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.blurSigma = 18,
    this.padding,
    this.margin,
    this.dark = false,
    this.borderColor,
    this.borderWidth = 1.25,
  });

  final Widget child;
  final double borderRadius;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final bool dark;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final effectiveBorder = borderColor ??
        (dark
            ? Colors.white.withValues(alpha: 0.28)
            : Colors.white.withValues(alpha: 0.85));

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: (dark ? AppColors.accentDark : AppColors.accent)
                .withValues(alpha: dark ? 0.26 : 0.09),
            blurRadius: dark ? 24 : 20,
            offset: const Offset(0, 8),
          ),
          if (!dark)
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.65),
              blurRadius: 1,
              offset: const Offset(0, -1),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [
                        AppColors.accentDark.withValues(alpha: 0.86),
                        AppColors.accent.withValues(alpha: 0.82),
                        AppColors.accentLight.withValues(alpha: 0.80),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.80),
                        Colors.white.withValues(alpha: 0.56),
                        AppColors.accentSoft.withValues(alpha: 0.48),
                      ],
              ),
              border: Border.all(color: effectiveBorder, width: borderWidth),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Subtle ambient ocean-teal radial glow orbs behind the main canvas so
/// frosted Liquid Glass cards and the curved navigation bar refract real depth.
class LiquidGlassBackdrop extends StatelessWidget {
  const LiquidGlassBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.background),
      child: Stack(
        children: [
          Positioned(
            top: 90,
            right: -70,
            child: _AmbientGlow(
              size: 240,
              color: AppColors.accentLight.withValues(alpha: 0.16),
            ),
          ),
          Positioned(
            top: 320,
            left: -90,
            child: _AmbientGlow(
              size: 260,
              color: AppColors.accent.withValues(alpha: 0.11),
            ),
          ),
          Positioned(
            bottom: 40,
            right: -50,
            child: _AmbientGlow(
              size: 220,
              color: AppColors.accentLight.withValues(alpha: 0.15),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow({
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color,
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft translucent specular orb for dark ocean-teal headers, hero cards,
/// and the splash screen.
class LiquidGlassOrb extends StatelessWidget {
  const LiquidGlassOrb({
    super.key,
    required this.size,
    this.opacity = 0.12,
  });

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.35),
            colors: [
              Colors.white.withValues(alpha: opacity * 1.5),
              Colors.white.withValues(alpha: opacity * 0.25),
              Colors.white.withValues(alpha: 0),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: opacity * 0.9),
            width: 1,
          ),
        ),
      ),
    );
  }
}
