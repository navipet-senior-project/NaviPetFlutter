import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/email_change.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/sticker.dart';

/// Collects the new email address and, when the backend asks for it, the
/// account password. The email itself changes on the code screen.
class ChangeEmailScreen extends StatefulWidget {
  const ChangeEmailScreen({
    super.key,
    this.initialEmail = '',
    this.requirePassword = false,
  });

  /// Prefills the field when the user comes back from the code screen.
  final String initialEmail;

  /// Opens on the password step. Set when a resend on the code screen was
  /// rejected with REAUTH_REQUIRED.
  final bool requirePassword;

  @override
  State<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends State<ChangeEmailScreen> {
  late final TextEditingController _email = TextEditingController(
    text: widget.initialEmail,
  );
  final _password = TextEditingController();
  late bool _needsPassword = widget.requirePassword;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final appState = context.read<AppState>();
    if (appState.isBusy) return;
    final email = normalizeEmail(_email.text);
    final invalid = validateNewEmail(
      email,
      currentEmail: appState.activeUser?.email ?? '',
    );
    if (invalid != null) {
      setState(() => _errorMessage = invalid);
      return;
    }
    if (_needsPassword && _password.text.isEmpty) {
      setState(() => _errorMessage = emailChangePasswordRequiredMessage);
      return;
    }
    setState(() => _errorMessage = null);

    final result = _needsPassword
        ? await appState.reauthenticateAndRequestEmailChange(
            newEmail: email,
            password: _password.text,
          )
        : await appState.requestEmailChange(email);
    if (!mounted) return;

    switch (result.status) {
      case EmailChangeStatus.codeSent:
        context.go(
          '/account/email/verify?email=${Uri.encodeQueryComponent(email)}',
        );
      case EmailChangeStatus.reauthRequired:
        setState(() {
          _needsPassword = true;
          _errorMessage = null;
        });
      case EmailChangeStatus.failure:
        setState(() => _errorMessage = result.message);
      case EmailChangeStatus.changed:
      case EmailChangeStatus.changedSignInRequired:
        break;
    }
  }

  void _goBack() => context.canPop() ? context.pop() : context.go('/account');

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final currentEmail = appState.activeUser?.email ?? '';
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      appBar: authAppBar(onBack: appState.isBusy ? null : _goBack),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Change your email',
                    textAlign: TextAlign.center,
                    style: NaviText.display(28),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Current email: $currentEmail',
                    textAlign: TextAlign.center,
                    style: NaviText.body(14, color: NaviColors.muted),
                  ),
                  const SizedBox(height: 12),
                  const SharkTip(
                    text:
                        "We'll send a six-digit code to the new address. Your "
                        'email changes only after you enter that code.',
                  ),
                  const SizedBox(height: 20),
                  StickerCard(
                    radius: 28,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AuthLabel('New email'),
                        TextField(
                          key: const ValueKey('change-email-field'),
                          controller: _email,
                          enabled: !appState.isBusy,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          style: NaviText.body(16),
                          textInputAction: _needsPassword
                              ? TextInputAction.next
                              : TextInputAction.done,
                          decoration: authInputDecoration(
                            hint: 'new@example.com',
                          ),
                          onSubmitted: (_) {
                            if (!_needsPassword) _submit();
                          },
                        ),
                        if (_needsPassword) ...[
                          const SizedBox(height: 16),
                          Text(
                            'For your security, enter your password to continue.',
                            style: NaviText.body(14),
                          ),
                          const SizedBox(height: 8),
                          const AuthLabel('Password'),
                          TextField(
                            key: const ValueKey('change-email-password-field'),
                            controller: _password,
                            enabled: !appState.isBusy,
                            obscureText: _obscurePassword,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            style: NaviText.body(16),
                            decoration: authInputDecoration(
                              suffixIcon: IconButton(
                                style: authIconButtonStyle(),
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                            onSubmitted: (_) => _submit(),
                          ),
                        ],
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          AuthBanner(_errorMessage!, isError: true),
                        ],
                        const SizedBox(height: 18),
                        KeyedSubtree(
                          key: const ValueKey('change-email-submit'),
                          child: AuthStickerButton(
                            busy: appState.isBusy,
                            onPressed: _submit,
                            label: _needsPassword
                                ? 'Confirm password and send code'
                                : 'Send verification code',
                          ),
                        ),
                      ],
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
}
