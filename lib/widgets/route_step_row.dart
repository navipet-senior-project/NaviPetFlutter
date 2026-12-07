import 'package:flutter/material.dart';

import '../data/navigation_models.dart';
import '../theme/app_theme.dart';

class RouteStepRow extends StatelessWidget {
  const RouteStepRow({
    super.key,
    required this.step,
    required this.index,
    this.isDestination = false,
  });

  final NavigationStep step;
  final int index;

  /// The brief's Interfaces section lists this as `required bool
  /// isDestination`, but its own Step-4 code template (the code actually
  /// shipped here) declares it optional with a `false` default — the brief
  /// contradicts itself. Kept optional deliberately: every call site today
  /// (`RoutePreviewSheet`'s `ListView.builder`) always passes it explicitly
  /// anyway, so the default only matters for call sites this task does not
  /// control yet (e.g. a future turn-by-turn screen rendering a single
  /// step), where "not the destination" is the safer implicit default.
  final bool isDestination;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step ${index + 1}. ${step.instruction}. ${step.distanceLabel}.',
    child: ExcludeSemantics(
      child: ListTile(
        minVerticalPadding: 12,
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: isDestination
              ? NaviColors.gold
              : NaviColors.shallows,
          child: Icon(_icon(step), size: 20, color: NaviColors.ink),
        ),
        title: Text(step.instruction, style: NaviText.body(15)),
        trailing: Text(
          step.distanceLabel,
          style: NaviText.body(13, color: NaviColors.muted),
        ),
      ),
    ),
  );

  static IconData _icon(NavigationStep step) {
    if (step.maneuverType == 'arrive') return Icons.flag_outlined;
    if (step.maneuverType == 'depart') return Icons.my_location;
    return switch (step.maneuverModifier) {
      'left' || 'sharp left' || 'slight left' => Icons.turn_left_rounded,
      'right' || 'sharp right' || 'slight right' => Icons.turn_right_rounded,
      'uturn' => Icons.u_turn_left_rounded,
      _ => Icons.straight_rounded,
    };
  }
}
