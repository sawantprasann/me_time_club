import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// Reasons a member can give when flagging. The keys match the server.
/// The two softer lines both send `other`; the label is stored in details.
const List<(String, String)> kReportReasons = [
  ('spam', 'This feels like spam'),
  ('inappropriate', 'The content feels inappropriate'),
  ('harassment', 'This feels harmful or unkind'),
  ('other', "It just doesn't feel right to me"),
  ('other', 'Something else'),
];

class ReportChoice {
  final String reason;
  final String? details;
  const ReportChoice(this.reason, this.details);
}

/// Community Guidelines. Members agree to these before posting in Circle.
/// Returns true when the member agrees.
Future<bool> showCommunityGuidelines(BuildContext context, AppTokens t) async {
  final agreed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Community Guidelines',
              style: AppTypography.playfair(20, t.text),
            ),
            const SizedBox(height: 12),
            Text(
              'Circle is a kind space for mothers. To post or reply, please agree:',
              style: AppTypography.lato400(14, t.text, height: 1.55),
            ),
            const SizedBox(height: 12),
            for (final line in const [
              'Be respectful. No harassment, hate, bullying, threats, or sexual content.',
              'There is no tolerance for objectionable or abusive content or users.',
              'Do not share anyone else\'s private information.',
              'You can report any post or comment, and block any member, from the menu on it.',
              'We review reports within 24 hours and remove content or suspend accounts that break these rules.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: t.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        line,
                        style: AppTypography.lato400(14, t.text, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  'I agree',
                  style: AppTypography.lato700(14, Colors.white),
                ),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(
                  'Not now',
                  style: AppTypography.lato700(13, t.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return agreed == true;
}

/// Asks why the member is flagging. Returns null if they leave.
/// [what] is "post" or "comment"; the card copy stays the same for both.
Future<ReportChoice?> showReportSheet(
  BuildContext context,
  AppTokens t, {
  required String what,
}) {
  assert(what.isNotEmpty);
  var step = 0;
  var key = kReportReasons.first.$1;
  var label = kReportReasons.first.$2;

  return showDialog<ReportChoice>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final card = step == 0
            ? _reasonList(
                t,
                onPick: (pickedKey, pickedLabel) => setSheet(() {
                  key = pickedKey;
                  label = pickedLabel;
                  step = 1;
                }),
                onBack: () => Navigator.of(ctx).pop(),
              )
            : _flagConfirm(
                t,
                label: label,
                onSend: () => Navigator.of(ctx).pop(ReportChoice(key, label)),
                onCancel: () => Navigator.of(ctx).pop(),
                onBack: () => setSheet(() => step = 0),
              );
        return Dialog(
          backgroundColor: t.card,
          insetPadding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: card,
          ),
        );
      },
    ),
  );
}

Widget _reasonList(
  AppTokens t, {
  required void Function(String key, String label) onPick,
  required VoidCallback onBack,
}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: Text(
          'HELP US UNDERSTAND',
          style: AppTypography.lato700(11, t.muted).copyWith(letterSpacing: 1.1),
        ),
      ),
      for (final option in kReportReasons)
        InkWell(
          onTap: () => onPick(option.$1, option.$2),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.border)),
            ),
            child: Text(option.$2, style: AppTypography.lato400(16, t.text, height: 1.35)),
          ),
        ),
      InkWell(
        onTap: onBack,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: t.border)),
          ),
          child: Text('← Go back', style: AppTypography.lato400(15, t.muted)),
        ),
      ),
    ],
  );
}

Widget _flagConfirm(
  AppTokens t, {
  required String label,
  required VoidCallback onSend,
  required VoidCallback onCancel,
  required VoidCallback onBack,
}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("You're flagging this as:", style: AppTypography.lato400(16, t.text)),
        const SizedBox(height: 8),
        Text('“$label”', style: AppTypography.cormorant600(22, t.accent, height: 1.2)),
        const SizedBox(height: 14),
        Text(
          'Our team will review this quietly.\nThank you for keeping this space safe.',
          style: AppTypography.lato400(15, t.muted, height: 1.45),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: onSend,
                style: FilledButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: const StadiumBorder(),
                ),
                child: Text('Send flag', style: AppTypography.lato700(14, Colors.white)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: t.text,
                  side: BorderSide(color: t.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: const StadiumBorder(),
                ),
                child: Text('Cancel', style: AppTypography.lato700(14, t.text)),
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: onBack,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(top: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text('← Go back', style: AppTypography.lato400(13, t.muted)),
        ),
      ],
    ),
  );
}

/// Asks permission before text is sent to the AI providers. Remembered once
/// given. Returns true when the member allows it.
Future<bool> showAiConsent(BuildContext context, AppTokens t) async {
  final allowed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: t.card,
      title: Text(
        'Before we write your page',
        style: AppTypography.playfair(18, t.text),
      ),
      content: Text(
        'To write your daily page and reflections, the text you enter is sent '
        'through our server to AI services from Anthropic and OpenAI. '
        'They process it to create the response, under their own terms.\n\n'
        'Only share what you are comfortable with. You can say no and still '
        'use the rest of the app. Details are in our Privacy Policy.',
        style: AppTypography.lato400(14, t.text, height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Not now', style: AppTypography.lato700(14, t.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text('Allow', style: AppTypography.lato700(14, t.accent)),
        ),
      ],
    ),
  );
  return allowed == true;
}
