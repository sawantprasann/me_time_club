import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/auth_input.dart';
import '../../widgets/shared_widgets.dart';

/// Opened from the link in the password reset email.
class ResetPasswordScreen extends StatefulWidget {
  /// Path of the link in the email. The website shows its own page at the same
  /// address when the app is not installed.
  static const path = '/account/password/edit';
  static const minLength = 8;

  final String token;

  /// Leaves this screen. [changed] is true once the new password is saved.
  final void Function(bool changed) onClose;

  const ResetPasswordScreen({
    super.key,
    required this.token,
    required this.onClose,
  });

  /// The token in a reset link, or null when [link] is some other address.
  static String? tokenFrom(String? link) {
    final uri = Uri.tryParse(link ?? '');
    if (uri == null || uri.path != path) return null;
    return uri.queryParameters['reset_password_token'] ?? '';
  }

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  static const _cream = Color(0xFFF5F0E8);
  static const _gold = Color(0xFFC4945A);
  static const _muted = Color(0xFF8A7D76);
  static const _rose = Color(0xFFB8706A);

  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.resetPassword(
        token: widget.token,
        password: _password.text,
      );
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1C1A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/chamomile_background.png', fit: BoxFit.cover),
          Container(color: const Color(0xFF2C2825).withValues(alpha: 0.75)),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 20,
                ),
                child: Column(
                  children: [
                    const AppLogo(size: 72),
                    const SizedBox(height: 16),
                    Text(
                      'Me Time Club',
                      style: AppTypography.playfair(34, _cream),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    _buildCard(),
                    if (!_done) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _saving ? null : () => widget.onClose(false),
                        child: Text(
                          'Cancel',
                          style: AppTypography.lato400(14, _gold),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2825).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFE8DDD5).withValues(alpha: 0.1),
        ),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _done ? 'PASSWORD CHANGED' : 'NEW PASSWORD',
              style: AppTypography.sectionLabel(_gold),
            ),
            const SizedBox(height: 12),
            Text(
              _done
                  ? 'Your new password is saved. Use it the next time you sign in.'
                  : 'Choose a new password with at least ${ResetPasswordScreen.minLength} characters.',
              style: AppTypography.lato400(
                13.5,
                _cream.withValues(alpha: 0.7),
                height: 1.5,
              ),
            ),
            if (!_done) ...[
              const SizedBox(height: 20),
              _buildField(
                controller: _password,
                hint: 'New password',
                action: TextInputAction.next,
                validator:
                    (value) =>
                        (value ?? '').length < ResetPasswordScreen.minLength
                            ? 'Use at least ${ResetPasswordScreen.minLength} characters'
                            : null,
              ),
              const SizedBox(height: 16),
              _buildField(
                controller: _confirmation,
                hint: 'Type it again',
                action: TextInputAction.done,
                validator:
                    (value) =>
                        value != _password.text
                            ? 'The passwords do not match'
                            : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(Icons.error_outline, color: _rose, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _error!,
                        style: AppTypography.lato400(12, _rose),
                      ),
                    ),
                  ],
                ),
              ],
            ],
            CTAButton(
              label: _done ? 'Continue' : 'Save new password',
              onTap: _done ? () => widget.onClose(true) : _save,
              loading: _saving,
              loadingLabel: 'Saving…',
              t: AppTokens.day,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required TextInputAction action,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_saving,
      obscureText: _obscure,
      autofillHints: const [AutofillHints.newPassword],
      textInputAction: action,
      onFieldSubmitted: action == TextInputAction.done ? (_) => _save() : null,
      cursorColor: _rose,
      style: AppTypography.lato400(15, _cream),
      decoration: authInputDecoration(
        hint: hint,
        icon: Icons.lock_outline_rounded,
        suffixIcon: GestureDetector(
          onTap: () => setState(() => _obscure = !_obscure),
          child: Icon(
            _obscure
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            color: _muted,
            size: 20,
          ),
        ),
      ),
      validator: validator,
    );
  }
}
