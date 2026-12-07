import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import 'profile_avatar.dart';

/// The same account entry point on the map, calendar, and pet screens.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.activeUser;
    final fill = user?.avatarColor ?? NaviColors.gold;
    // Ink initials on light avatar colours, white on dark ones (WCAG contrast).
    final ink = fill.computeLuminance() > 0.18
        ? NaviColors.ink
        : NaviColors.white;
    return IconButton(
      tooltip: 'Account settings',
      onPressed: () => context.push('/account'),
      icon: ProfileAvatar(
        name: user?.name ?? '?',
        color: fill,
        imageUrl: user?.avatarUrl,
        size: 32,
        initialStyle: NaviText.display(15, color: ink),
        onImageError: state.reportAvatarLoadFailed,
      ),
    );
  }
}
