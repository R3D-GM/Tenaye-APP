import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_preferences.dart';
import '../services/auth_service.dart';
import '../services/health_api_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'documents_screen.dart';
import 'my_care_screen.dart';
import 'profile_screen.dart';

class MainLayoutWrapper extends StatefulWidget {
  const MainLayoutWrapper({super.key, this.authService});

  final AuthService? authService;

  @override
  State<MainLayoutWrapper> createState() => _MainLayoutWrapperState();
}

class _MainLayoutWrapperState extends State<MainLayoutWrapper> {
  int _currentIndex = 0;
  late final AuthService _authService =
      widget.authService ?? AuthService.instance;
  late final HealthApiService _api =
      HealthApiService(authService: _authService);
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _screens = [
      HomeScreen(
        authService: _authService,
        api: _api,
        onTabSelected: (index) => setState(() => _currentIndex = index),
      ),
      DocumentsScreen(api: _api),
      MyCareScreen(
        api: _api,
        authService: _authService,
        // The empty Medications page sends the person to the Documents tab
        onGoToDocuments: () => setState(() => _currentIndex = 1),
      ),
      ProfileScreen(authService: _authService),
    ];
    SyncService.instance.syncNow(_api).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final overlayStyle = _currentIndex == 0
        ? const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          )
        : const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
          );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: _screens,
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) {
            setState(() {
              _currentIndex = index;
            });
          },
          selectedItemColor: AppColors.accent,
          unselectedItemColor: AppColors.textMuted,
          type: BottomNavigationBarType.fixed,
          showUnselectedLabels: true,
          items: [
            const BottomNavigationBarItem(
                icon: Icon(Icons.home_outlined), label: 'Home'),
            const BottomNavigationBarItem(
                icon: Icon(Icons.description_outlined), label: 'Documents'),
            BottomNavigationBarItem(
                icon: const Icon(Icons.medication_outlined),
                label: AppPreferences.language == 'am'
                    ? 'የጤና ክትትል'
                    : 'My Care'),
            const BottomNavigationBarItem(
                icon: Icon(Icons.person_outline), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}