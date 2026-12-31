import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_time_club/screens/auth/login_screen.dart';

void main() {
  Future<void> openDialog(WidgetTester tester, String email) async {
    tester.view.physicalSize = const Size(430, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          onLoginSuccess: (_) {},
          onNeedsOnboarding: (_) {},
          onNavigateToRegister: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, email);
    final link = find.text('Forgot password?');
    expect(
      tester.getTopLeft(link).dy,
      greaterThan(tester.getBottomLeft(find.byType(TextFormField).last).dy),
    );
    expect(
      tester.getBottomLeft(link).dy,
      lessThan(tester.getTopLeft(find.text('Enter Sanctuary')).dy),
    );
    await tester.tap(link);
    await tester.pumpAndSettle();
  }

  testWidgets('Forgot password sends the typed email and shows the reply', (
    tester,
  ) async {
    final requests = <http.Request>[];
    await http.runWithClient(
      () async {
        await openDialog(tester, 'mama@example.com');
        await tester.tap(find.text('Send link'));
        await tester.pumpAndSettle();
      },
      () => MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({'message': 'Link sent.'}), 200);
      }),
    );

    expect(requests.single.url.path, '/api/v1/auth/password');
    expect(jsonDecode(requests.single.body)['user']['email'], 'mama@example.com');
    expect(find.text('CHECK YOUR EMAIL'), findsOneWidget);
    expect(find.text('Link sent.'), findsOneWidget);
  });

  testWidgets('Forgot password rejects a bad email and shows server errors', (
    tester,
  ) async {
    var calls = 0;
    await http.runWithClient(
      () async {
        await openDialog(tester, 'mama');
        await tester.tap(find.text('Send link'));
        await tester.pumpAndSettle();
        expect(find.text('Please enter a valid email address'), findsOneWidget);
        expect(calls, 0);

        await tester.enterText(find.byType(TextField).last, 'mama@example.com');
        await tester.tap(find.text('Send link'));
        await tester.pumpAndSettle();
      },
      () => MockClient((_) async {
        calls++;
        return http.Response(jsonEncode({'error': 'Try later.'}), 429);
      }),
    );

    expect(calls, 1);
    expect(find.text('Try later.'), findsOneWidget);
    expect(find.text('Send link'), findsOneWidget);
  });
}
