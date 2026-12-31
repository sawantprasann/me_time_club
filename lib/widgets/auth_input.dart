import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// Dark boxed field style used on the sign-in card and password screens.
InputDecoration authInputDecoration({
  required String hint,
  required IconData icon,
  Widget? suffixIcon,
  String? errorText,
}) {
  const muted = Color(0xFF8A7D76);
  const rose = Color(0xFFB8706A);
  final line = const Color(0xFFE8DDD5).withValues(alpha: 0.15);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTypography.lato400(15, muted),
    prefixIcon: Icon(icon, color: muted, size: 20),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: const Color(0xFF1E1C1A),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: border(line),
    enabledBorder: border(line),
    disabledBorder: border(line),
    focusedBorder: border(rose, 1.5),
    errorBorder: border(rose),
    focusedErrorBorder: border(rose, 1.5),
    errorText: errorText,
    errorMaxLines: 3,
    errorStyle: AppTypography.lato400(12, rose),
  );
}
