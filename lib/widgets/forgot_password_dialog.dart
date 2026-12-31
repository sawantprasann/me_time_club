import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/tokens.dart';
import 'auth_input.dart';
import 'shared_widgets.dart';

/// Asks for an email and requests a password reset link for it.
class ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;
  final bool Function(String email) isValidEmail;

  const ForgotPasswordDialog({
    super.key,
    required this.initialEmail,
    required this.isValidEmail,
  });

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  static const _cream = Color(0xFFF5F0E8);
  static const _gold = Color(0xFFC4945A);
  static const _rose = Color(0xFFB8706A);

  late final _controller = TextEditingController(text: widget.initialEmail);
  bool _sending = false;
  String? _error;
  String? _sentMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final email = _controller.text.trim();
    if (!widget.isValidEmail(email)) {
      setState(() => _error = 'Please enter a valid email address');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await ApiService.requestPasswordReset(email: email);
      if (mounted) setState(() => _sentMessage = message);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentMessage != null;
    final line = const Color(0xFFE8DDD5).withValues(alpha: 0.15);
    return Dialog(
      backgroundColor: const Color(0xFF2C2825),
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: line),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sent ? 'CHECK YOUR EMAIL' : 'RESET PASSWORD',
              style: AppTypography.sectionLabel(_gold),
            ),
            const SizedBox(height: 12),
            Text(
              _sentMessage ??
                  "Enter your email and we'll send you a link to reset your password.",
              style: AppTypography.lato400(
                13.5,
                _cream.withValues(alpha: 0.7),
                height: 1.5,
              ),
            ),
            if (!sent) ...[
              const SizedBox(height: 20),
              TextField(
                controller: _controller,
                enabled: !_sending,
                autofocus: widget.initialEmail.isEmpty,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                cursorColor: _rose,
                style: AppTypography.lato400(15, _cream),
                decoration: authInputDecoration(
                  hint: 'email@example.com',
                  icon: Icons.email_outlined,
                  errorText: _error,
                ),
              ),
            ],
            CTAButton(
              label: sent ? 'Done' : 'Send link',
              onTap: sent ? () => Navigator.pop(context) : _send,
              loading: _sending,
              loadingLabel: 'Sending…',
              t: AppTokens.day,
            ),
            if (!sent)
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Cancel',
                    style: AppTypography.lato400(14, _gold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
