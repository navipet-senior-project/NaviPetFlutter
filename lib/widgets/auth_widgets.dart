import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'sticker.dart';

/// Sticker Arcade building blocks shared by the auth and account screens.
/// Buttons stay Material buttons (so semantics and tests keep working) and are
/// wrapped in the sticker outline + hard shadow.

/// Back button for auth app bars: a round sticker with an arrow.
Widget authBackButton(VoidCallback? onPressed) => Center(
  child: StickerIconButton(
    icon: Icons.arrow_back,
    onPressed: onPressed,
    tooltip: 'Back',
  ),
);

PreferredSizeWidget authAppBar({VoidCallback? onBack, String? title}) => AppBar(
  backgroundColor: NaviColors.shallows,
  surfaceTintColor: NaviColors.shallows,
  elevation: 0,
  scrolledUnderElevation: 0,
  centerTitle: true,
  title: title == null ? null : Text(title, style: NaviText.display(22)),
  leading: authBackButton(onBack),
);

/// Fredoka 600 label that sits above an input.
class AuthLabel extends StatelessWidget {
  const AuthLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 6),
    child: Text(text, style: NaviText.display(16, weight: FontWeight.w600)),
  );
}

/// White fill, 3px ink border, radius 16.
InputDecoration authInputDecoration({
  String? hint,
  String? label,
  bool hasError = false,
  IconData? prefixIcon,
  Widget? suffixIcon,
  String? errorText,
}) {
  OutlineInputBorder outline(Color color, [double width = Sticker.border]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  final edge = hasError || errorText != null
      ? NaviColors.danger
      : NaviColors.ink;
  return InputDecoration(
    counterText: '',
    hintText: hint,
    labelText: label,
    errorText: errorText,
    errorStyle: NaviText.body(12, color: NaviColors.danger),
    hintStyle: NaviText.body(
      16,
      weight: FontWeight.w600,
      color: NaviColors.muted,
    ),
    labelStyle: NaviText.body(
      16,
      weight: FontWeight.w600,
      color: NaviColors.muted,
    ),
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, color: NaviColors.ink, size: 22),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: NaviColors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: outline(edge),
    enabledBorder: outline(edge),
    focusedBorder: outline(edge, 3.5),
    errorBorder: outline(NaviColors.danger),
    focusedErrorBorder: outline(NaviColors.danger, 3.5),
    disabledBorder: outline(NaviColors.muted),
  );
}

/// Style for the eye / clear icon buttons inside inputs.
ButtonStyle authIconButtonStyle() => IconButton.styleFrom(
  foregroundColor: NaviColors.ink,
  minimumSize: const Size(44, 44),
);

/// Text link button: ink, Nunito 800, 44px target.
ButtonStyle authLinkStyle({double size = 14}) => TextButton.styleFrom(
  foregroundColor: NaviColors.ink,
  minimumSize: const Size(44, 44),
  textStyle: NaviText.body(size, weight: FontWeight.w800),
);

/// A Material [ElevatedButton] dressed as a sticker: gold by default, white
/// when [secondary]. Pass [label] or a custom [child].
class AuthStickerButton extends StatelessWidget {
  const AuthStickerButton({
    super.key,
    this.label,
    this.child,
    required this.onPressed,
    this.busy = false,
    this.secondary = false,
    this.height = 56,
  }) : assert(label != null || child != null);

  final String? label;
  final Widget? child;
  final VoidCallback? onPressed;
  final bool busy;
  final bool secondary;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return Opacity(
      opacity: onPressed == null && !busy ? 0.55 : 1,
      child: Container(
        height: height,
        margin: const EdgeInsets.only(bottom: 5),
        decoration: Sticker.box(
          color: secondary ? NaviColors.white : NaviColors.gold,
          radius: 22,
        ),
        child: ElevatedButton(
          onPressed: enabled ? onPressed : null,
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: NaviColors.ink,
            disabledForegroundColor: NaviColors.ink,
            shadowColor: Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            textStyle: NaviText.display(20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(19),
            ),
          ),
          child: busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: NaviColors.ink,
                  ),
                )
              : child ??
                    Text(
                      label!,
                      textAlign: TextAlign.center,
                      style: NaviText.display(20),
                    ),
        ),
      ),
    );
  }
}

/// Rounded notice for errors / success, ink outline.
class AuthBanner extends StatelessWidget {
  const AuthBanner(this.message, {super.key, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: Sticker.box(
      color: isError ? NaviColors.swatchCoral : NaviColors.swatchMint,
      radius: 16,
      depth: 0,
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: NaviText.body(14, color: NaviColors.ink, height: 1.35),
    ),
  );
}

class SecurityHeader extends StatelessWidget {
  const SecurityHeader({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: KeyedSubtree(
              key: const Key('security-back'),
              child: authBackButton(onBack),
            ),
          ),
          Text('Beach ID Security', style: NaviText.display(20)),
        ],
      ),
    );
  }
}

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.trailingArrow = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool trailingArrow;

  @override
  Widget build(BuildContext context) {
    return AuthStickerButton(
      onPressed: onPressed,
      busy: busy,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: NaviText.display(20)),
          if (trailingArrow) ...[
            const SizedBox(width: 10),
            const Icon(Icons.arrow_forward, size: 20, color: NaviColors.ink),
          ],
        ],
      ),
    );
  }
}

class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.prefixIcon,
    this.suffixIcon,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthLabel(label),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          obscureText: obscureText,
          autocorrect: false,
          enableSuggestions: !obscureText,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          maxLength: maxLength,
          style: NaviText.body(16),
          decoration: authInputDecoration(
            hint: hint,
            hasError: hasError,
            prefixIcon: prefixIcon,
            suffixIcon: suffixIcon,
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline,
                size: 16,
                color: NaviColors.danger,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  errorText!,
                  style: NaviText.body(12, color: NaviColors.danger),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class AuthStatusIcon extends StatelessWidget {
  const AuthStatusIcon({
    super.key,
    required this.icon,
    this.iconColor = NaviColors.ink,
    this.backgroundColor = NaviColors.gold,
  });

  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: Border.all(color: NaviColors.ink, width: Sticker.border),
        boxShadow: Sticker.shadow(3),
      ),
      child: Icon(icon, color: iconColor, size: 34),
    );
  }
}

/// Sticker-framed shark mascot used as the header of auth screens.
class AuthShark extends StatelessWidget {
  const AuthShark({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    final pixelRatio =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final physicalSize = size * pixelRatio;
    final cacheWidth = physicalSize.isFinite ? physicalSize.ceil() : 0;
    return Container(
      width: size,
      height: size,
      margin: const EdgeInsets.only(bottom: 5),
      padding: EdgeInsets.all(size * 0.1),
      decoration: Sticker.box(color: NaviColors.gold, radius: size * 0.3),
      child: Image.asset(
        'assets/images/navipet-open.png',
        cacheWidth: cacheWidth > 0 && cacheWidth < 1080 ? cacheWidth : null,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        semanticLabel: 'NaviPet shark mascot',
      ),
    );
  }
}
