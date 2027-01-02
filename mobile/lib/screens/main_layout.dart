import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_preferences.dart';
import '../services/auth_service.dart';
import '../services/health_api_service.dart';
import '../services/sync_service.dart';
import '../widgets/curved_bottom_nav_bar.dart';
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
  int _myCareRefreshKey = 0;
  late final AuthService _authService =
      widget.authService ?? AuthService.instance;
  late final HealthApiService _api =
      HealthApiService(authService: _authService);

  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
      if (index == 2) {
        _myCareRefreshKey += 1;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    SyncService.instance.syncNow(_api).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    const overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    );

    final screens = [
      HomeScreen(
        authService: _authService,
        api: _api,
        onTabSelected: _selectTab,
      ),
      DocumentsScreen(api: _api),
      MyCareScreen(
        api: _api,
        authService: _authService,
        refreshKey: _myCareRefreshKey,
        // The empty Medications page sends the person to the Documents tab
        onGoToDocuments: () => _selectTab(1),
      ),
      ProfileScreen(authService: _authService),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: _currentIndex,
          children: screens,
        ),
        bottomNavigationBar: CurvedBottomNavBar(
          currentIndex: _currentIndex,
          onTap: _selectTab,
          items: [
            const CurvedNavItem(
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
              label: 'Home',
            ),
            const CurvedNavItem(
              icon: Icons.description_outlined,
              activeIcon: Icons.description_rounded,
              label: 'Documents',
            ),
            CurvedNavItem(
              icon: Icons.medication_outlined,
              activeIcon: Icons.medication_rounded,
              label:
                  AppPreferences.language == 'am' ? 'የጤና ክትትል' : 'My Care',
            ),
            const CurvedNavItem(
              icon: Icons.person_outline,
              activeIcon: Icons.person_rounded,
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
