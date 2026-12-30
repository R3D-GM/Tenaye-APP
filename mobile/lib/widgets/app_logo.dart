import 'package:flutter/material.dart';

/// The Tenaye app mark: white hand holding a phone with a medical cross,
/// on our teal background. Shown on the splash and login screens.
class AppLogo extends StatelessWidget {
  final double size;

  const AppLogo({super.key, this.size = 160});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/images/tenaye_logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
