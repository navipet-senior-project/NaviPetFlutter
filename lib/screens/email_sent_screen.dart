import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/sticker.dart';

class EmailSentScreen extends StatelessWidget {
  const EmailSentScreen({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      appBar: authAppBar(onBack: () => context.go('/forgot-password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: AuthStatusIcon(
                      icon: Icons.mark_email_read_outlined,
                      backgroundColor: NaviColors.kelp,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Email sent',
                    textAlign: TextAlign.center,
                    style: NaviText.display(30),
                  ),
                  const SizedBox(height: 12),
                  SharkTip(
                    text: 'We sent a six-digit password reset code to\n$email',
                  ),
                  const SizedBox(height: 24),
                  AuthStickerButton(
                    label: 'Enter verification code',
                    onPressed: email.isEmpty
                        ? null
                        : () => context.go(
                            Uri(
                              path: '/verify-email',
                              queryParameters: {
                                'email': email,
                                'purpose': 'recovery',
                              },
                            ).toString(),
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
