import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/liquid_glass.dart';
import 'auth/login_screen.dart';
import 'main_layout.dart';

/// The very first screen shown when the app launches: the logo, the app name
/// and the tagline in Amharic on our teal background. It stays for a few
/// seconds, then moves on to Login (or straight to Home when the person is
/// already signed in).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.authService});

  final AuthService? authService;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  /// How long the splash screen stays on screen at least.
  static const Duration _minimumSplashTime = Duration(seconds: 3);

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

    // Keeps the splash visible even when the session check is very quick
    final minimumTime = Future<void>.delayed(_minimumSplashTime);

    try {
      final hasSession = await _authService.restoreSession();
      await minimumTime;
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
        _restoreError =
            'Could not restore your session. Check your connection.';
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // White clock and battery icons on the ocean-teal gradient
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: AppColors.brandGradient,
          ),
          child: Stack(
            children: [
              const Positioned(
                top: -60,
                right: -50,
                child: LiquidGlassOrb(size: 240, opacity: 0.14),
              ),
              const Positioned(
                bottom: -80,
                left: -60,
                child: LiquidGlassOrb(size: 260, opacity: 0.10),
              ),
              const Positioned(
                top: 190,
                left: 36,
                child: LiquidGlassOrb(size: 72, opacity: 0.10),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOut,
                    builder: (context, value, child) => Opacity(
                      opacity: value,
                      child: Transform.translate(
                        offset: Offset(0, (1 - value) * 12),
                        child: child,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AppLogo(size: 118),
                        const SizedBox(height: 24),
                        const Text(
                          'ጤናዬ',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'ጤናዎን በእጅዎ ያድርጉ',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: Color(0xE6FFFFFF),
                          ),
                        ),
                        if (_isCheckingSession) ...[
                          const SizedBox(height: 28),
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                        ],
                        if (_restoreError case final error?) ...[
                          const SizedBox(height: 20),
                          Text(
                            error,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xE6FFFFFF)),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: _restoreSession,
                            style: TextButton.styleFrom(
                                foregroundColor: Colors.white),
                            child: const Text('Retry'),
                          ),
                          TextButton(
                            onPressed: _continueToLogin,
                            style: TextButton.styleFrom(
                                foregroundColor: Colors.white),
                            child: const Text('Sign in'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
