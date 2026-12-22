import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/profile_service.dart';
import '../../theme/app_theme.dart';
import '../main_layout.dart';
import 'health_profile_setup_screen.dart';

/// Shown for a moment right after signing in. It checks the health profile:
/// if the person has not filled it in yet, it opens the health profile form,
/// otherwise it opens Home. If the check fails, it just opens Home.
class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key, this.authService});

  final AuthService? authService;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    Widget next;
    try {
      final profile =
          await ProfileService(authService: widget.authService).getProfile();
      next = profile.isEmpty
          ? HealthProfileSetupScreen(authService: widget.authService)
          : MainLayoutWrapper(authService: widget.authService);
    } catch (_) {
      // Never block the person because the profile could not be loaded
      next = MainLayoutWrapper(authService: widget.authService);
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
    );
  }
}
