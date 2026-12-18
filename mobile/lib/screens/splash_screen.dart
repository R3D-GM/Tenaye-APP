import 'dart:async';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import 'auth/login_screen.dart';
import 'main_layout.dart';

/// The very first screen shown when the app launches. Just the logo,
/// app name, and tagline on our cream background — then it moves on to
/// Login automatically after a short delay.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.authService});

  final AuthService? authService;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final AuthService _authService;
  String? _restoreError;
  bool _isCheckingSession = true;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService.instance;
    unawaited(_restoreSession());
  }

  Future<void> _restoreSession() async {
    setState(() {
      _isCheckingSession = true;
      _restoreError = null;
    });
    try {
      final hasSession = await _authService.restoreSession();
      if (!mounted) return;
      _openApp(hasSession);
    } on AuthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isCheckingSession = false;
        _restoreError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingSession = false;
        _restoreError = 'Could not restore your session. Check your connection.';
      });
    }
  }

  void _openApp(bool hasSession) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => hasSession
            ? MainLayoutWrapper(authService: _authService)
            : LoginScreen(authService: _authService),
      ),
    );
  }

  void _continueToLogin() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(authService: _authService),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 150),
            const SizedBox(height: 28),
            const Text(
              'Tenaye',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your medical records, understood.',
              style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
            ),
            if (_isCheckingSession) ...[
              const SizedBox(height: 24),
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
            if (_restoreError case final error?) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: _restoreSession, child: const Text('Retry')),
              TextButton(onPressed: _continueToLogin, child: const Text('Sign in')),
            ],
          ],
        ),
      ),
    );
  }
}