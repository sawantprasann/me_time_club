import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// Reasons a member can give when reporting. The keys match the server.
const List<(String, String)> kReportReasons = [
  ('spam', 'Spam or advertising'),
  ('harassment', 'Harassment or bullying'),
  ('inappropriate', 'Inappropriate or offensive'),
  ('self_harm', 'Self-harm or danger'),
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

/// Asks why the member is reporting. Returns null if they cancel.
Future<ReportChoice?> showReportSheet(
  BuildContext context,
  AppTokens t, {
  required String what,
}) {
  String reason = kReportReasons.first.$1;
  final details = TextEditingController();

  return showModalBottomSheet<ReportChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Report $what', style: AppTypography.playfair(20, t.text)),
                const SizedBox(height: 6),
                Text(
                  'It will be hidden for you right away. We review reports within 24 hours.',
                  style: AppTypography.lato400(13, t.muted, height: 1.5),
                ),
                const SizedBox(height: 12),
                for (final option in kReportReasons)
                  InkWell(
                    onTap: () => setSheet(() => reason = option.$1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            reason == option.$1
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: reason == option.$1 ? t.accent : t.muted,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              option.$2,
                              style: AppTypography.lato400(15, t.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: details,
                  maxLength: 500,
                  maxLines: 3,
                  style: AppTypography.lato400(14, t.text),
                  decoration: InputDecoration(
                    hintText: 'Anything else we should know? (optional)',
                    hintStyle: AppTypography.lato400(14, t.muted),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: t.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: t.accent),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(
                      ReportChoice(reason, details.text),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: t.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Send report',
                      style: AppTypography.lato700(14, Colors.white),
                    ),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(
                      'Cancel',
                      style: AppTypography.lato700(13, t.muted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Confirms blocking. Returns true when the member confirms.
Future<bool> confirmBlockMember(BuildContext context, AppTokens t) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: t.card,
      title: Text('Block this member?', style: AppTypography.playfair(18, t.text)),
      content: Text(
        'You won\'t see their posts or comments, and they won\'t see yours. '
        'They aren\'t told. You can unblock them any time in Me → Blocked members.',
        style: AppTypography.lato400(14, t.text, height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Cancel', style: AppTypography.lato700(14, t.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            'Block',
            style: AppTypography.lato700(14, const Color(0xFFD9534F)),
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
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
