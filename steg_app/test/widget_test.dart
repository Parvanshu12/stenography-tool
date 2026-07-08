// ==============================================================================
// Basic Smoke Test for StegSecureApp
// ==============================================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:steg_app/main.dart';

void main() {
  testWidgets('StegSecure app launches and renders correctly', (WidgetTester tester) async {
    // 1. Build our app and trigger a frame.
    await tester.pumpWidget(const StegSecureApp());

    // 2. Verify that the title of the app 'StegSecure' is rendered in the AppBar.
    expect(find.text('StegSecure'), findsOneWidget);

    // 3. Verify that the Tab Bar options are visible.
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Extract'), findsOneWidget);
    expect(find.text('Analyze'), findsOneWidget);
  });
}
