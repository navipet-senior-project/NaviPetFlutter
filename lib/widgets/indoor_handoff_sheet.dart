import 'package:flutter/material.dart';

import '../data/indoor_floor_coverage.dart';
import '../data/navigation_models.dart';
import '../theme/app_theme.dart';
import 'sticker.dart';

/// Building arrival copy. Direction to a room, never a walkable indoor route.
class IndoorHandoffSheet extends StatelessWidget {
  const IndoorHandoffSheet({
    super.key,
    required this.destination,
    required this.padding,
    required this.onScan,
    required this.onBack,
  });

  final NaviDestination destination;
  final EdgeInsets padding;
  final VoidCallback onScan;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final floor = destination.floorNumber;
    final covered = indoorScanCovered(destination.buildingCode, floor);
    final note = NaviText.body(
      14,
      weight: FontWeight.w700,
      color: NaviColors.muted,
    );
    return Container(
      decoration: Sticker.box(color: NaviColors.paper, radius: 28, depth: 5),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, padding.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Building reached', style: NaviText.display(26)),
            const SizedBox(height: 4),
            Text(
              'Continue indoors to ${destination.name}.',
              style: NaviText.body(16),
            ),
            Text('Direction to the room, not turn-by-turn.', style: note),
            Text(
              'Stairs, elevators, and mobility routing are unavailable.',
              style: note,
            ),
            if (!covered)
              Text(
                floor == null || floor.isEmpty
                    ? 'Indoor scanning is not available for this building.'
                    : 'Floor $floor is not scanned.',
                style: note,
              ),
            if (covered &&
                destination.indoorDestinationId?.trim().isNotEmpty != true)
              Text(
                'No saved door position. You can still scan to find your position.',
                style: note,
              ),
            const SizedBox(height: 12),
            if (covered) StickerButton(label: 'Scan AR', onPressed: onScan),
            StickerButton.secondary(label: 'Return to map', onPressed: onBack),
          ],
        ),
      ),
    );
  }
}
