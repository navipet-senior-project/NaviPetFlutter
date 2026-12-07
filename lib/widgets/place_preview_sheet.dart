import 'package:flutter/material.dart';

import '../data/campus_place.dart';
import '../data/navigation_flow_state.dart';
import '../theme/app_theme.dart';
import 'sticker.dart';

/// Bottom card describing the selected place. It never starts navigation —
/// the user must choose Directions.
class PlacePreviewSheet extends StatelessWidget {
  const PlacePreviewSheet({
    super.key,
    required this.state,
    required this.onDirections,
    required this.onClose,
  });

  final FlowPlacePreview state;
  final VoidCallback onDirections;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final place = state.place;
    final subtitleParts = <String>[
      place.subtitle,
      if (place.floorNumber != null) 'Floor ${place.floorNumber}',
    ];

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
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: Text(
                    place.title,
                    style: NaviText.display(26, height: 1.15),
                  ),
                ),
                Semantics(
                  label: 'Close place details',
                  button: true,
                  child: StickerIconButton(
                    tooltip: 'Close place details',
                    onPressed: onClose,
                    icon: Icons.close_rounded,
                  ),
                ),
              ],
            ),
            Text(
              subtitleParts.join(' · '),
              style: NaviText.body(
                15,
                weight: FontWeight.w700,
                color: NaviColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: StickerPill(
                color: NaviColors.swatchSun,
                height: 30,
                child: Text(
                  _typeLabel(place.type),
                  style: NaviText.display(13, weight: FontWeight.w600),
                ),
              ),
            ),
            if (!state.routable) ...[
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: NaviColors.muted,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Expanded(
                    child: Text(
                      "We don't have a map pin for this place yet.",
                      style: TextStyle(color: NaviColors.muted),
                    ),
                  ),
                ],
              ),
            ],
            if (state.destination case final destination?) ...[
              const SizedBox(height: AppSpacing.sm),
              if (destination.footprint == null)
                const Text(
                  'Building outline unavailable. Arrival uses the map marker.',
                  style: TextStyle(color: NaviColors.muted),
                ),
              if (destination.entranceCoordinate == null)
                const Text(
                  'Directions use the map marker. A verified entrance is unavailable.',
                  style: TextStyle(color: NaviColors.muted),
                ),
            ],
            const SizedBox(height: AppSpacing.xl),
            // Kept as a FilledButton (tests inspect it), styled as a sticker.
            Opacity(
              opacity: state.routable ? 1 : 0.55,
              child: Container(
                height: 56,
                margin: const EdgeInsets.only(bottom: 5),
                decoration: Sticker.box(
                  color: NaviColors.gold,
                  radius: 22,
                  depth: 5,
                ),
                child: FilledButton.icon(
                  onPressed: state.routable ? onDirections : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    disabledBackgroundColor: Colors.transparent,
                    foregroundColor: NaviColors.ink,
                    disabledForegroundColor: NaviColors.ink,
                    textStyle: NaviText.display(20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(19),
                    ),
                  ),
                  icon: const Icon(Icons.directions_walk_rounded),
                  label: const Text('Directions'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _typeLabel(CampusDestinationType type) => switch (type) {
    CampusDestinationType.building => 'Building',
    CampusDestinationType.room => 'Room',
    CampusDestinationType.entrance => 'Entrance',
    CampusDestinationType.parking => 'Parking',
    CampusDestinationType.dining => 'Dining',
    CampusDestinationType.service => 'Service',
    CampusDestinationType.amenity => 'Amenity',
    CampusDestinationType.transit => 'Transit',
    CampusDestinationType.housing => 'Housing',
    CampusDestinationType.landmark => 'Landmark',
    CampusDestinationType.external => 'Off campus',
  };
}
