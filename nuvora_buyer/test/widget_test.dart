// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nuvora_buyer/main.dart';

void main() {
  testWidgets('shows Buyer sign-in and registration entry point', (WidgetTester tester) async {
    // Signed out: the splash must hand over to the sign-in screen.
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await tester.pumpWidget(const NuvoraBuyerApp());

    // The splash now holds the first screen for the named minimum time
    // (~3s), then navigates. Pump past that and let any transition settle.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back buyer'), findsOneWidget);
    expect(find.text('Sign in to Shop'), findsOneWidget);
    expect(find.text('New to Nuvora? '), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
  });
}
