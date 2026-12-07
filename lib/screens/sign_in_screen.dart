import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/sticker.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final appState = context.read<AppState>();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showMessage('Enter your email and password.');
      return;
    }

    final result = await appState.signIn(email: email, password: password);
    if (!mounted) return;

    switch (result.status) {
      case AuthActionStatus.authenticated:
        context.go('/map');
      case AuthActionStatus.emailVerificationRequired:
      case AuthActionStatus.passwordResetCodeSent:
      case AuthActionStatus.passwordRecoveryVerified:
      case AuthActionStatus.codeResent:
        break;
      case AuthActionStatus.failure:
        _showMessage(result.message ?? 'Authentication failed.');
    }
  }

  Future<void> _continueAsGuest() async {
    final result = await context.read<AppState>().continueAsGuest();
    if (!mounted) return;
    if (result.status == AuthActionStatus.authenticated) {
      context.go('/map');
    } else {
      _showMessage(
        result.message ??
            'Guest sign-in failed. Enable anonymous sign-ins in Supabase Auth.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AuthShark(size: 88)),
                  const SizedBox(height: 9),
                  Text(
                    'NaviPet',
                    textAlign: TextAlign.center,
                    style: NaviText.display(40, height: 1.2),
                  ),
                  Text(
                    'Your shark knows the way to class.',
                    textAlign: TextAlign.center,
                    style: NaviText.body(16, color: NaviColors.muted),
                  ),
                  const SizedBox(height: 20),
                  if (!appState.isAuthenticationConfigured) ...[
                    _configurationNotice(),
                    const SizedBox(height: 16),
                  ],
                  StickerCard(
                    radius: 28,
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          label: 'Email',
                          controller: _emailController,
                          icon: Icons.mail_outline,
                          hint: 'hello@navipet.com',
                          keyboardType: TextInputType.emailAddress,
                          action: TextInputAction.next,
                        ),
                        const SizedBox(height: 14),
                        _field(
                          label: 'Password',
                          controller: _passwordController,
                          icon: Icons.lock_outline,
                          hint: '••••••••',
                          obscure: !_showPassword,
                          action: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          trailing: IconButton(
                            style: authIconButtonStyle(),
                            tooltip: _showPassword
                                ? 'Hide password'
                                : 'Show password',
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 24,
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            style: authLinkStyle(),
                            onPressed: appState.isBusy
                                ? null
                                : () => context.go('/forgot-password'),
                            child: const Text('Forgot password?'),
                          ),
                        ),
                        _primaryButton(appState),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _modeButton(appState),
                  TextButton(
                    style: authLinkStyle(size: 15),
                    onPressed: appState.isBusy || !appState.isSupabaseConfigured
                        ? null
                        : _continueAsGuest,
                    child: const Text('Continue as Guest'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'By signing in, you agree to our Terms & Privacy Policy',
                    textAlign: TextAlign.center,
                    style: NaviText.body(
                      12,
                      weight: FontWeight.w600,
                      color: NaviColors.muted,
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

  Widget _configurationNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: Sticker.box(
        color: NaviColors.swatchSun,
        radius: 16,
        depth: 0,
      ),
      child: Text(
        'Authentication setup required: add Supabase and backend values to .env.',
        style: NaviText.body(13, weight: FontWeight.w700),
      ),
    );
  }

  Widget _primaryButton(AppState appState) {
    return AuthStickerButton(
      label: 'Sign In',
      busy: appState.isBusy,
      onPressed: appState.isAuthenticationConfigured ? _submit : null,
    );
  }

  Widget _modeButton(AppState appState) {
    return AuthStickerButton(
      label: 'Create Account',
      secondary: true,
      onPressed: appState.isBusy ? null : () => context.go('/register'),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? action,
    ValueChanged<String>? onSubmitted,
    Widget? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthLabel(label),
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          textInputAction: action,
          onSubmitted: onSubmitted,
          autocorrect: false,
          enableSuggestions: !obscure,
          style: NaviText.body(16),
          decoration: authInputDecoration(
            hint: hint,
            prefixIcon: icon,
            suffixIcon: trailing,
          ),
        ),
      ],
    );
  }
}
