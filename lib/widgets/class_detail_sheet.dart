import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/course_class.dart';
import '../theme/app_theme.dart';
import 'class_editor_sheet.dart';
import 'sticker.dart';

/// Opens the details for [course]; Edit class swaps to the editor.
void showClassDetailSheet(BuildContext context, CourseClass course) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: NaviColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      side: BorderSide(color: NaviColors.ink, width: Sticker.border),
    ),
    builder: (sheetContext) => ClassDetailSheet(
      course: course,
      completions: context.read<AppState>().completionCountFor(course.id),
      onEdit: () {
        Navigator.pop(sheetContext);
        showClassEditorSheet(context, course);
      },
    ),
  );
}

/// The details a calendar block leaves out: when the class meets, where,
/// and achievement progress, with a way into the editor.
class ClassDetailSheet extends StatelessWidget {
  const ClassDetailSheet({
    super.key,
    required this.course,
    required this.completions,
    required this.onEdit,
  });

  final CourseClass course;
  final int completions;
  final VoidCallback onEdit;

  /// Completions needed to fill an achievement.
  static const goal = 5;

  static const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// `1 task completed · 1/5`.
  static String progressLabel(int count) =>
      '$count ${count == 1 ? 'task' : 'tasks'} completed · '
      '${count.clamp(0, goal)}/$goal';

  @override
  Widget build(BuildContext context) {
    final days = ([...course.weekdays]..sort())
        .where((day) => day >= 1 && day <= 7)
        .map((day) => _dayNames[day - 1])
        .join(', ');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.sm,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(course.courseCode, style: NaviText.display(24)),
            Text(
              course.courseName,
              style: NaviText.body(
                15,
                weight: FontWeight.w600,
                color: NaviColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _row(Icons.schedule, '$days · ${course.timeRangeLabel}'),
            _row(
              course.isOnline
                  ? Icons.videocam_outlined
                  : Icons.location_on_outlined,
              course.locationLabel,
            ),
            _row(Icons.workspace_premium_outlined, progressLabel(completions)),
            Padding(
              padding: const EdgeInsets.only(left: 32, top: 2),
              child: XpBar(
                value: completions.clamp(0, goal) / goal,
                height: 16,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            StickerButton(
              label: 'Edit class',
              icon: Icons.edit_outlined,
              onPressed: onEdit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Row(
      children: [
        Icon(icon, size: 22, color: NaviColors.ink),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(text, style: NaviText.body(15))),
      ],
    ),
  );
}
