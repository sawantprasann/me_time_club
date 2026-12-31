// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:me_time_club/main.dart';
import 'package:me_time_club/models/user_profile.dart';

void main() {
  testWidgets('Welcome screen smoke test', (WidgetTester tester) async {
    // Initialize mock values for SharedPreferences
    SharedPreferences.setMockInitialValues({});

    // Build our app and trigger a frame.
    await tester.pumpWidget(const MeTimeClubApp());
    await tester.pumpAndSettle();

    // Verify that the welcome screen elements are shown.
    expect(find.text('Me Time Club'), findsOneWidget);
    expect(find.text('Your daily sanctuary.'), findsOneWidget);
    expect(find.text('BETA'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
  });

  testWidgets('Beta button on home opens the Beta card in the Me tab', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(430, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'user_profile': jsonEncode(
        UserProfile(name: 'Test', token: 'token').toJson(),
      ),
    });

    await tester.pumpWidget(const MeTimeClubApp());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    final card = find.text("YOU'RE INVITED · BETA");
    expect(card.hitTestable(), findsNothing);

    await tester.tap(find.text('Me'));
    await tester.pump();
    expect(find.text('BETA'), findsNothing);
    expect(find.text('Help us build this'), findsNothing);
    final order = [
      card,
      find.text('hello@momtimeclub.com'),
      find.text('momtimeclub.com'),
      find.text('PRIVATE LETTERS'),
    ].map((f) => tester.getTopLeft(f).dy).toList();
    expect(order, [...order]..sort());
    expect(card.hitTestable(), findsNothing);

    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.tap(find.text('BETA'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(card.hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
