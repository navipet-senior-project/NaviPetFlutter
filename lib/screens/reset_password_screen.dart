import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/password_requirements.dart';
import '../widgets/sticker.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _showPassword = false;
  bool _showConfirm = false;
  String? _passwordError;
  String? _confirmError;
  String? _requestError;

  bool get _passwordIsValid => PasswordRules.isValid(_passwordController.text);
  bool get _passwordsMatch =>
      _confirmController.text.isNotEmpty &&
      _passwordController.text == _confirmController.text;
  bool get _canSubmit => _passwordIsValid && _passwordsMatch;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _passwordController.text;
    final confirm = _confirmController.text;
    final validPassword = PasswordRules.isValid(password);
    if (!validPassword || password != confirm) {
      setState(() {
        _passwordError = validPassword
            ? null
            : 'Your password does not meet all requirements.';
        _confirmError = password == confirm ? null : 'Passwords do not match.';
        _requestError = null;
      });
      return;
    }

    setState(() {
      _passwordError = null;
      _confirmError = null;
      _requestError = null;
    });
    final result = await context.read<AppState>().resetPassword(
      newPassword: password,
      confirmPassword: confirm,
    );
    if (!mounted) return;
    if (result.status == AuthActionStatus.authenticated) {
      context.go('/map');
    } else {
      setState(() {
        _requestError = result.message ?? 'Could not reset the password.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: AuthStatusIcon(icon: Icons.password_outlined),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Create a new password',
                    textAlign: TextAlign.center,
                    style: NaviText.display(28),
                  ),
                  const SizedBox(height: 12),
                  const SharkTip(
                    text:
                        'Choose a strong password that meets every requirement.',
                  ),
                  const SizedBox(height: 20),
                  StickerCard(
                    radius: 28,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _passwordField(
                          key: const ValueKey('new-password'),
                          label: 'New password',
                          controller: _passwordController,
                          obscure: !_showPassword,
                          error: _passwordError,
                          onToggle: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                        const SizedBox(height: 10),
                        PasswordRequirements(
                          password: _passwordController.text,
                        ),
                        const SizedBox(height: 14),
                        _passwordField(
                          key: const ValueKey('confirm-new-password'),
                          label: 'Confirm new password',
                          controller: _confirmController,
                          obscure: !_showConfirm,
                          error: _confirmError,
                          onToggle: () =>
                              setState(() => _showConfirm = !_showConfirm),
                          onSubmitted: (_) {
                            if (!appState.isBusy) _submit();
                          },
                        ),
                        if (_requestError != null) ...[
                          const SizedBox(height: 12),
                          AuthBanner(_requestError!, isError: true),
                          TextButton(
                            style: authLinkStyle(size: 15),
                            onPressed: appState.isBusy
                                ? null
                                : () => context.go('/forgot-password'),
                            child: const Text('Request a new code'),
                          ),
                        ],
                        const SizedBox(height: 16),
                        AuthStickerButton(
                          label: 'Reset password',
                          busy: appState.isBusy,
                          onPressed: _canSubmit ? _submit : null,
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

  Widget _passwordField({
    required Key key,
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required String? error,
    required VoidCallback onToggle,
    ValueChanged<String>? onSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthLabel(label),
        TextField(
          key: key,
          controller: controller,
          obscureText: obscure,
          style: NaviText.body(16),
          textInputAction: onSubmitted == null
              ? TextInputAction.next
              : TextInputAction.done,
          onChanged: (_) => setState(() {
            _passwordError = null;
            _confirmError =
                _confirmController.text.isNotEmpty &&
                    _confirmController.text != _passwordController.text
                ? 'Passwords do not match.'
                : null;
            _requestError = null;
          }),
          onSubmitted: onSubmitted,
          decoration: authInputDecoration(
            errorText: error,
            suffixIcon: IconButton(
              style: authIconButtonStyle(),
              tooltip: obscure ? 'Show password' : 'Hide password',
              onPressed: onToggle,
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
