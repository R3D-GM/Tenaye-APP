import 'package:flutter_test/flutter_test.dart';
import 'package:tenaye/main.dart';

void main() {
  testWidgets('App loads Home Screen successfully', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const TenayeApp());

    // Verify that the Home Screen text is showing up.
    expect(find.text('Ask about yourself'), findsOneWidget);
  });
}