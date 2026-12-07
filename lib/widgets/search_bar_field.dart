import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Reusable pill search bar, ported from the RN `components/SearchBar.tsx`.
///
/// When [onPressed] is provided the field becomes a read-only button (the RN
/// component disables the input and forwards the press), which is how the Map
/// screen uses it to navigate to Search.
class SearchBarField extends StatelessWidget {
  const SearchBarField({
    super.key,
    this.placeholder = 'Search destination',
    this.onPressed,
    this.right,
  });

  final String placeholder;
  final VoidCallback? onPressed;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      margin: const EdgeInsets.only(bottom: 3),
      decoration: Sticker.box(color: NaviColors.white, radius: 26, depth: 3),
      child: Row(
        children: [
          Expanded(
            child: onPressed == null
                ? Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 22,
                        color: NaviColors.ink,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        placeholder,
                        style: NaviText.body(16, color: NaviColors.muted),
                      ),
                    ],
                  )
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onPressed,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search_rounded,
                          size: 22,
                          color: NaviColors.ink,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          placeholder,
                          style: NaviText.body(16, color: NaviColors.muted),
                        ),
                      ],
                    ),
                  ),
          ),
          if (right != null) ...[const SizedBox(width: AppSpacing.sm), right!],
        ],
      ),
    );
  }
}
