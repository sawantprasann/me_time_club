import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/tokens.dart';
import '../widgets/community_sheets.dart';

/// Remembers that the member agreed to send their text to the AI providers.
class AiConsent {
  static const _key = 'ai_data_sharing_consent_v1';

  static Future<bool> isGiven() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Returns true when the member has agreed, asking once if they have not.
  static Future<bool> ensure(BuildContext context, AppTokens t) async {
    if (await isGiven()) return true;
    if (!context.mounted) return false;
    final allowed = await showAiConsent(context, t);
    if (allowed) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_key, true);
      } catch (_) {}
    }
    return allowed;
  }
}
