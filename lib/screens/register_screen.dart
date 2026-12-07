import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/password_requirements.dart';
import '../widgets/sticker.dart';

/// Dedicated sign-up screen backed by the NaviPet backend's email-code
/// registration flow (`AppState.signUp` -> `RegistrationGateway`).
///
/// Registration continues on `/verify-email`, where the six-digit code creates
/// a Supabase session through the backend's `/auth/verify-otp` endpoint.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _agreedToTerms = false;
  bool _submitAttempted = false;
  String? _role;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool _isValidEmail(String value) => _emailPattern.hasMatch(value);

  String? _requiredError(TextEditingController controller, String message) =>
      _submitAttempted && controller.text.trim().isEmpty ? message : null;

  String? get _firstNameError =>
      _requiredError(_firstNameController, 'Enter your first name.');

  String? get _lastNameError =>
      _requiredError(_lastNameController, 'Enter your last name.');

  String? get _emailError {
    final value = _emailController.text.trim();
    if (value.isEmpty) {
      return _submitAttempted ? 'Enter your email address.' : null;
    }
    return _isValidEmail(value) ? null : 'Please enter a valid email address.';
  }

  String? get _passwordError =>
      _submitAttempted && _passwordController.text.isEmpty
      ? 'Enter a password.'
      : null;

  String? get _confirmPasswordError {
    final confirm = _confirmPasswordController.text;
    if (confirm.isEmpty) {
      return _submitAttempted ? 'Confirm your password.' : null;
    }
    return confirm == _passwordController.text
        ? null
        : 'Passwords do not match.';
  }

  String? get _roleError =>
      _submitAttempted && _role == null ? 'Select a role.' : null;

  String? get _termsError => _submitAttempted && !_agreedToTerms
      ? 'Agree to the Terms to continue.'
      : null;

  bool get _passwordMeetsRules =>
      PasswordRules.isValid(_passwordController.text);

  bool get _isFormValid =>
      _firstNameController.text.trim().isNotEmpty &&
      _lastNameController.text.trim().isNotEmpty &&
      _isValidEmail(_emailController.text.trim()) &&
      _passwordMeetsRules &&
      _confirmPasswordController.text == _passwordController.text &&
      _confirmPasswordController.text.isNotEmpty &&
      _role != null &&
      _agreedToTerms;

  void _goToSignIn() => context.go('/signin');

  void _goToVerification() {
    final email = _emailController.text.trim();
    if (!_isValidEmail(email)) {
      setState(() {
        _statusMessage = 'Enter your email address to verify its code.';
        _statusIsError = true;
      });
      return;
    }
    context.go(
      Uri(path: '/verify-email', queryParameters: {'email': email}).toString(),
    );
  }

  void _attemptSubmit() {
    setState(() => _submitAttempted = true);
    if (_isFormValid) _submit();
  }

  Future<void> _submit() async {
    final appState = context.read<AppState>();
    final result = await appState.signUp(
      firstName: _firstNameController.text.trim(),
      lastName: _lastNameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text,
      role: _role!,
    );
    if (!mounted) return;

    switch (result.status) {
      case AuthActionStatus.emailVerificationRequired:
        final email = _emailController.text.trim();
        context.go(
          Uri(
            path: '/verify-email',
            queryParameters: {'email': email},
          ).toString(),
        );
      case AuthActionStatus.failure:
        setState(() {
          _statusMessage = result.message ?? 'Registration failed.';
          _statusIsError = true;
        });
      case AuthActionStatus.authenticated:
      case AuthActionStatus.passwordResetCodeSent:
      case AuthActionStatus.passwordRecoveryVerified:
      case AuthActionStatus.codeResent:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      appBar: authAppBar(onBack: _goToSignIn),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Create your account',
                    style: NaviText.display(32, height: 1.15),
                  ),
                  const SizedBox(height: 12),
                  const SharkTip(
                    text:
                        'Join the pack! Fill out the details below to get started.',
                  ),
                  const SizedBox(height: 20),
                  if (_statusMessage != null) ...[
                    _statusBanner(),
                    const SizedBox(height: 12),
                  ],
                  StickerCard(
                    radius: 28,
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          label: 'First Name',
                          controller: _firstNameController,
                          hint: 'e.g. Alex',
                          textInputAction: TextInputAction.next,
                          errorText: _firstNameError,
                        ),
                        const SizedBox(height: 14),
                        _field(
                          label: 'Last Name',
                          controller: _lastNameController,
                          hint: 'e.g. Shark',
                          textInputAction: TextInputAction.next,
                          errorText: _lastNameError,
                        ),
                        const SizedBox(height: 14),
                        const AuthLabel('Role'),
                        DropdownButtonFormField<String>(
                          key: const ValueKey('registration-role'),
                          initialValue: _role,
                          hint: Text(
                            'Select a role',
                            style: NaviText.body(
                              16,
                              weight: FontWeight.w600,
                              color: NaviColors.muted,
                            ),
                          ),
                          style: NaviText.body(16),
                          iconEnabledColor: NaviColors.ink,
                          borderRadius: BorderRadius.circular(16),
                          decoration: authInputDecoration(
                            hasError: _roleError != null,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'student',
                              child: Text('Student'),
                            ),
                            DropdownMenuItem(
                              value: 'professor',
                              child: Text('Professor'),
                            ),
                          ],
                          onChanged: (value) => setState(() => _role = value),
                        ),
                        if (_roleError case final error?) _errorLine(error),
                        const SizedBox(height: 14),
                        _field(
                          label: 'Campus Email',
                          controller: _emailController,
                          hint: 'hello@navipet.com',
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          errorText: _emailError,
                        ),
                        const SizedBox(height: 14),
                        _field(
                          label: 'Password',
                          controller: _passwordController,
                          hint: '••••••••',
                          obscureText: !_showPassword,
                          textInputAction: TextInputAction.next,
                          errorText: _passwordError,
                          trailing: _eye(
                            _showPassword,
                            () =>
                                setState(() => _showPassword = !_showPassword),
                          ),
                        ),
                        const SizedBox(height: 8),
                        PasswordRequirements(
                          password: _passwordController.text,
                          unmetColor: _submitAttempted
                              ? NaviColors.danger
                              : null,
                        ),
                        const SizedBox(height: 10),
                        _field(
                          label: 'Confirm Password',
                          controller: _confirmPasswordController,
                          hint: '••••••••',
                          obscureText: !_showConfirmPassword,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) {
                            if (!appState.isBusy) _attemptSubmit();
                          },
                          errorText: _confirmPasswordError,
                          trailing: _eye(
                            _showConfirmPassword,
                            () => setState(
                              () =>
                                  _showConfirmPassword = !_showConfirmPassword,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _termsRow(),
                        if (_termsError case final error?) _errorLine(error),
                        const SizedBox(height: 14),
                        _submitButton(appState),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: authLinkStyle(size: 15),
                    onPressed: appState.isBusy ? null : _goToVerification,
                    child: const Text('Already have a verification code?'),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account? ',
                        style: NaviText.body(
                          14,
                          weight: FontWeight.w600,
                          color: NaviColors.muted,
                        ),
                      ),
                      TextButton(
                        style: authLinkStyle(size: 14),
                        onPressed: _goToSignIn,
                        child: const Text('Sign in'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _eye(bool shown, VoidCallback onPressed) => IconButton(
    style: authIconButtonStyle(),
    tooltip: shown ? 'Hide password' : 'Show password',
    onPressed: onPressed,
    icon: Icon(
      shown ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      size: 24,
    ),
  );

  Widget _statusBanner() =>
      AuthBanner(_statusMessage!, isError: _statusIsError);

  Widget _termsRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Checkbox(
          value: _agreedToTerms,
          activeColor: NaviColors.gold,
          checkColor: NaviColors.ink,
          side: const BorderSide(color: NaviColors.ink, width: 3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          onChanged: (value) => setState(() => _agreedToTerms = value ?? false),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            'I agree to the Terms of Service and Privacy Policy',
            style: NaviText.body(13, weight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _submitButton(AppState appState) => AuthStickerButton(
    label: 'Create account',
    busy: appState.isBusy,
    onPressed: _attemptSubmit,
  );

  Widget _field({
    required String label,
    required TextEditingController controller,
    required String hint,
    bool obscureText = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
    String? errorText,
    Widget? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthLabel(label),
        TextField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          onChanged: (_) => setState(() {}),
          autocorrect: false,
          enableSuggestions: !obscureText,
          style: NaviText.body(16),
          decoration: authInputDecoration(
            hasError: errorText != null,
            hint: hint,
            suffixIcon: trailing,
          ),
        ),
        if (errorText != null) _errorLine(errorText),
      ],
    );
  }

  Widget _errorLine(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, top: 4),
    child: Row(
      children: [
        const Icon(Icons.info_outline, size: 14, color: NaviColors.danger),
        const SizedBox(width: 4),
        Expanded(
          child: Text(text, style: NaviText.body(12, color: NaviColors.danger)),
        ),
      ],
    ),
  );
}
