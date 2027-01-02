import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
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
      // White clock and battery icons on the teal background
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.accent,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            // Fades in and slides up a little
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
                  const _SplashLogo(),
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
                    style: TextStyle(fontSize: 15, color: Color(0xE6FFFFFF)),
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
                      style:
                          TextButton.styleFrom(foregroundColor: Colors.white),
                      child: const Text('Retry'),
                    ),
                    TextButton(
                      onPressed: _continueToLogin,
                      style:
                          TextButton.styleFrom(foregroundColor: Colors.white),
                      child: const Text('Sign in'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Tenaye logo centered cleanly on its matching navy background.
class _SplashLogo extends StatelessWidget {
  const _SplashLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28.5),
        child: Image.asset(
          'assets/images/tenaye_logo.png',
          width: 112,
          height: 112,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}
