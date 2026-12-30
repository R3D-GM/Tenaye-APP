import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/auth/login_screen.dart';
import 'services/api_config.dart';
import 'services/app_preferences.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: SystemUiOverlay.values,
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );
  await ApiConfig.load();
  await AppPreferences.load();
  await NotificationService.instance.init();
  runApp(const TenayeApp());
}

class TenayeApp extends StatelessWidget {
  const TenayeApp({super.key, this.authService});

  final AuthService? authService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tenaye — Health Records Wallet',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routes: {
        '/login': (_) => LoginScreen(authService: authService),
      },
      home: SplashScreen(authService: authService),
    );
  }
}
