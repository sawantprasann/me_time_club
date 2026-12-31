import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_time_club/main.dart';
import 'package:me_time_club/screens/auth/reset_password_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _link =
    'https://api.momtimeclub.com/account/password/edit?reset_password_token=abc-123_x';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  // What the phone sends when a link opens the app while it is running.
  Future<void> openLink(WidgetTester tester, String link) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': link, 'state': null}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  test('Only the reset link gives a token', () {
    expect(ResetPasswordScreen.tokenFrom(_link), 'abc-123_x');
    expect(ResetPasswordScreen.tokenFrom('/account/password/edit'), '');
    expect(ResetPasswordScreen.tokenFrom('/'), isNull);
    expect(ResetPasswordScreen.tokenFrom(null), isNull);
  });

  testWidgets('Reset link saves the password and leads to sign in', (
    tester,
  ) async {
    useTallScreen(tester);
    final requests = <http.Request>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MeTimeClubApp());
        await tester.pumpAndSettle();
        await openLink(tester, _link);
        expect(find.text('NEW PASSWORD'), findsOneWidget);

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.first, 'short');
        await tester.enterText(fields.last, 'other');
        await tester.tap(find.text('Save new password'));
        await tester.pumpAndSettle();
        expect(find.text('Use at least 8 characters'), findsOneWidget);
        expect(find.text('The passwords do not match'), findsOneWidget);
        expect(requests, isEmpty);

        await tester.enterText(fields.first, 'new-pass-1');
        await tester.enterText(fields.last, 'new-pass-1');
        await tester.tap(find.text('Save new password'));
        await tester.pumpAndSettle();
      },
      () => MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({'message': 'Saved.'}), 200);
      }),
    );

    expect(requests.single.method, 'PATCH');
    expect(requests.single.url.path, '/api/v1/auth/password');
    expect(jsonDecode(requests.single.body)['user'], {
      'reset_password_token': 'abc-123_x',
      'password': 'new-pass-1',
      'password_confirmation': 'new-pass-1',
    });
    expect(find.text('PASSWORD CHANGED'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('SIGN IN'), findsOneWidget);
  });

  testWidgets('An expired link shows the server message', (tester) async {
    useTallScreen(tester);
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MeTimeClubApp());
        await tester.pumpAndSettle();
        await openLink(tester, _link);
        for (final field in [0, 1]) {
          await tester.enterText(
            find.byType(TextFormField).at(field),
            'new-pass-1',
          );
        }
        await tester.tap(find.text('Save new password'));
        await tester.pumpAndSettle();
      },
      () => MockClient(
        (_) async =>
            http.Response(jsonEncode({'error': 'This link has expired.'}), 422),
      ),
    );
    expect(find.text('This link has expired.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with email'), findsOneWidget);
  });

  testWidgets('Starting the app from the link opens the reset screen', (
    tester,
  ) async {
    useTallScreen(tester);
    tester.platformDispatcher.defaultRouteNameTestValue = _link;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(const MeTimeClubApp());
    await tester.pumpAndSettle();
    expect(find.text('NEW PASSWORD'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with email'), findsOneWidget);
  });
}
