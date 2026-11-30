import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:me_time_club/models/circle_response.dart';
import 'package:me_time_club/services/api_service.dart';
import 'package:me_time_club/theme/tokens.dart';
import 'package:me_time_club/widgets/circle_post_card.dart';

Future<void> pumpCard(
  WidgetTester tester, {
  bool mine = false,
  VoidCallback? onReport,
  VoidCallback? onBlock,
  List<CircleReply> replies = const [],
  Future<void> Function(CircleReply)? onReportComment,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CirclePostCard(
            t: AppTokens.day,
            author: 'a mama',
            body: 'A hard night.',
            time: '1h ago',
            mine: mine,
            replies: replies,
            onReportPost: onReport,
            onBlockPost: onBlock,
            onReportComment: onReportComment,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows report and block on someone else\'s post', (tester) async {
    var reported = false;
    var blocked = false;
    await pumpCard(
      tester,
      onReport: () => reported = true,
      onBlock: () => blocked = true,
    );

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Flag this post'), findsOneWidget);
    expect(find.text('See less from this mama'), findsOneWidget);

    await tester.tap(find.text('Flag this post'));
    await tester.pumpAndSettle();
    expect(reported, isTrue);

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See less from this mama'));
    await tester.pumpAndSettle();
    expect(blocked, isTrue);
  });

  testWidgets('does not show the menu on your own post', (tester) async {
    await pumpCard(tester, mine: true, onReport: () {}, onBlock: () {});
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
  });

  testWidgets('shows report on other members\' comments only', (tester) async {
    CircleReply? reported;
    await pumpCard(
      tester,
      replies: const [
        CircleReply(id: 1, author: 'A Mum', body: 'Hugs.', mine: false),
        CircleReply(id: 2, author: 'Me', body: 'Thanks.', mine: true),
      ],
      onReportComment: (reply) async => reported = reply,
    );

    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flag this comment'));
    await tester.pumpAndSettle();
    expect(reported?.id, 1);
  });

  testWidgets('keeps a reply when the member dismisses the guidelines', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CirclePostCard(
              t: AppTokens.day,
              author: 'a mama',
              body: 'A hard night.',
              time: '1h ago',
              onSendReply: (_) async => throw const ReplyCancelled(),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Respond'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Still here');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(find.text('Still here'), findsOneWidget);
    expect(find.textContaining('could not be sent'), findsNothing);
  });

  testWidgets('shows the server message when a reply is rejected', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CirclePostCard(
              t: AppTokens.day,
              author: 'a mama',
              body: 'A hard night.',
              time: '1h ago',
              onSendReply: (_) async => throw ApiException(
                "That language isn't allowed in Circle. Please keep it kind.",
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Respond'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'kill yourself');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(find.textContaining("isn't allowed"), findsOneWidget);
    expect(find.text('kill yourself'), findsOneWidget);
  });
}
