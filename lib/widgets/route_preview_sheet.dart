import 'package:flutter/material.dart';

import '../data/navigation_flow_state.dart';
import '../data/navigation_models.dart';
import '../data/travel_mode.dart';
import '../theme/app_theme.dart';
import 'route_step_row.dart';
import 'sticker.dart';
import 'travel_mode_selector.dart';

/// Collapsed: the summary and the primary action.
/// Expanded: the same summary plus the ordered step list.
class RoutePreviewSheet extends StatelessWidget {
  const RoutePreviewSheet({
    super.key,
    required this.destination,
    required this.origin,
    required this.plan,
    required this.expanded,
    required this.onPrimary,
    required this.onToggleSteps,
    required this.onModeChanged,
    required this.onSelectRoute,
    required this.onEditOrigin,
  });

  final NaviDestination destination;
  final RouteOrigin origin;
  final RoutePlan plan;
  final bool expanded;
  final VoidCallback onPrimary;
  final VoidCallback onToggleSteps;
  final ValueChanged<TravelMode> onModeChanged;
  final ValueChanged<int> onSelectRoute;
  final VoidCallback onEditOrigin;

  @override
  Widget build(BuildContext context) {
    final route = plan.selected;
    final primaryLabel = origin.canStartGuidance
        ? 'Start route'
        : 'Preview route';

    return Container(
      decoration: Sticker.box(color: NaviColors.paper, radius: 28, depth: 5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: NaviColors.ink.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        route.durationLabel,
                        style: NaviText.display(28, height: 1.1),
                      ),
                      Text(
                        route.distanceLabel,
                        style: NaviText.body(
                          14,
                          weight: FontWeight.w800,
                          color: NaviColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        destination.name,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NaviText.display(18),
                      ),
                      TextButton.icon(
                        onPressed: onEditOrigin,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: NaviColors.ink,
                          textStyle: NaviText.body(13, weight: FontWeight.w800),
                        ),
                        icon: const Icon(Icons.swap_vert_rounded, size: 16),
                        label: Text(
                          'From ${origin.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            TravelModeSelector(selected: plan.mode, onChanged: onModeChanged),
            for (final warning in plan.warnings) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: NaviColors.muted,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      warning,
                      style: NaviText.body(
                        13,
                        weight: FontWeight.w700,
                        color: NaviColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            // The shark speaks the next step in plain words.
            if (!expanded && route.steps.isNotEmpty) ...[
              SharkTip(text: route.steps.first.instruction, sharkSize: 44),
              const SizedBox(height: AppSpacing.md),
            ],
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: StickerButton.secondary(
                    label: expanded ? 'Hide steps' : 'Steps',
                    onPressed: onToggleSteps,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 3,
                  child: StickerButton(
                    label: primaryLabel,
                    onPressed: onPrimary,
                  ),
                ),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: AppSpacing.lg),
              Divider(
                height: 1,
                thickness: 2,
                color: NaviColors.ink.withValues(alpha: 0.15),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: route.steps.length,
                  itemBuilder: (context, index) => RouteStepRow(
                    step: route.steps[index],
                    index: index,
                    isDestination: index == route.steps.length - 1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
