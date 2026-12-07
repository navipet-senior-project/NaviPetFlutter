import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/sticker.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  final _emailController = TextEditingController();
  String? _emailError;
  String? _requestError;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() {
        _emailError = 'Enter a valid email address.';
        _requestError = null;
      });
      return;
    }

    setState(() {
      _emailError = null;
      _requestError = null;
    });
    final result = await context.read<AppState>().requestPasswordReset(email);
    if (!mounted) return;
    if (result.status == AuthActionStatus.passwordResetCodeSent) {
      context.go(
        Uri(path: '/email-sent', queryParameters: {'email': email}).toString(),
      );
    } else {
      setState(() {
        _requestError = result.message ?? 'Could not send the reset code.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      appBar: authAppBar(
        onBack: appState.isBusy ? null : () => context.go('/signin'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: AuthStatusIcon(icon: Icons.lock_reset),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Forgot password?',
                    textAlign: TextAlign.center,
                    style: NaviText.display(28),
                  ),
                  const SizedBox(height: 12),
                  const SharkTip(
                    text:
                        'Enter your account email and we’ll send a verification code.',
                  ),
                  const SizedBox(height: 20),
                  StickerCard(
                    radius: 28,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AuthLabel('Email address'),
                        TextField(
                          key: const ValueKey('forgot-password-email'),
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          style: NaviText.body(16),
                          onChanged: (_) => setState(() {
                            _emailError = null;
                            _requestError = null;
                          }),
                          onSubmitted: (_) {
                            if (!appState.isBusy) _submit();
                          },
                          decoration: authInputDecoration(
                            hint: 'hello@navipet.com',
                            prefixIcon: Icons.mail_outline,
                            errorText: _emailError,
                          ),
                        ),
                        if (_requestError != null) ...[
                          const SizedBox(height: 12),
                          AuthBanner(_requestError!, isError: true),
                        ],
                        const SizedBox(height: 16),
                        AuthStickerButton(
                          label: 'Send verification code',
                          busy: appState.isBusy,
                          onPressed: _submit,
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
