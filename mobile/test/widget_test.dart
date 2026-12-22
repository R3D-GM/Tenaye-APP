import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tenaye/main.dart';
import 'package:tenaye/services/auth_service.dart';

class _MemoryRefreshTokenStore implements RefreshTokenStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> delete() async {}
}

void main() {
  testWidgets('App opens sign-in when no saved session exists',
      (WidgetTester tester) async {
    final authService = AuthService(
      client:
          MockClient((_) async => throw StateError('Unexpected HTTP request')),
      tokenStore: _MemoryRefreshTokenStore(),
    );
    await tester.pumpWidget(TenayeApp(authService: authService));

    // The splash screen stays on screen for a few seconds
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
