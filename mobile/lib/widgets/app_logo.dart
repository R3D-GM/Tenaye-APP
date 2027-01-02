import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The Tenaye app mark blended into the ocean-teal theme and framed with a
/// crisp translucent liquid-glass rim.
class AppLogo extends StatelessWidget {
  final double size;

  const AppLogo({super.key, this.size = 160});

  @override
  Widget build(BuildContext context) {
    final outerRadius = size * 0.24;
    final innerRadius = outerRadius > 1.5 ? outerRadius - 1.5 : outerRadius;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(outerRadius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.34),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentDark.withValues(alpha: 0.24),
            blurRadius: size * 0.22,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(innerRadius),
        child: Image.asset(
          'assets/images/tenaye_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}
