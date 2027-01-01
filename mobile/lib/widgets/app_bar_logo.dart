import 'package:flutter/material.dart';

import 'app_logo.dart';

/// The small Tenaye logo shown on the right side of a screen's app bar.
class AppBarLogo extends StatelessWidget {
  const AppBarLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 4, right: 16),
      child: Center(child: AppLogo(size: 32)),
    );
  }
}
