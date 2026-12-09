import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/pet_economy_preview.dart';
import '../data/course_class.dart';
import '../theme/app_theme.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/account_button.dart';
import '../widgets/class_detail_sheet.dart';
import '../widgets/class_editor_sheet.dart';
import '../widgets/schedule_calendar.dart';
import '../widgets/sticker.dart';

class ChecklistScreen extends StatefulWidget {
  const ChecklistScreen({super.key, this.focusDailyTasks = false});

  final bool focusDailyTasks;

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  // Set on the label, not through ButtonStyle.textStyle, which would replace
  // the theme's label style and drop the brand font.
  static final _buttonLabel = NaviText.display(16);

  DateTime _selectedDate = DateTime.now();
  CalendarView _view = CalendarView.week;
  Timer? _onlineTimer;
  final _pageController = ScrollController();
  final _dailyTasksKey = GlobalKey();
  bool _focusDailyTasksRequested = false;

  @override
  void initState() {
    super.initState();
    // Only the running online-session counters change every second.
    var wasRunning = false;
    _onlineTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final running = context.read<AppState>().hasRunningOnlineSession;
      if (running || wasRunning) setState(() {});
      wasRunning = running;
    });
  }

  @override
  void dispose() {
    _onlineTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _edit(BuildContext context, [CourseClass? course]) =>
      showClassEditorSheet(context, course);

  void _showClass(BuildContext context, CourseClass course) =>
      showClassDetailSheet(context, course);

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final classes = state.classes;
    final tasks = state.dailyTasks(_selectedDate);
    if (!_focusDailyTasksRequested && widget.focusDailyTasks) {
      _focusDailyTasksRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _dailyTasksKey.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 350),
            alignment: .08,
          );
        }
      });
    }
    return Scaffold(
      backgroundColor: NaviColors.shallows,
      appBar: AppBar(
        backgroundColor: NaviColors.shallows,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 64,
        leading: Align(
          alignment: Alignment.centerRight,
          child: StickerIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/map'),
          ),
        ),
        title: Text('Calendar', style: NaviText.display(26)),
        actions: [const AccountButton(), const SizedBox(width: 8)],
      ),
      body: RefreshIndicator(
        onRefresh: state.refreshClasses,
        child: ListView(
          controller: _pageController,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          children: [
            _intro(context),
            const SizedBox(height: AppSpacing.lg),
            _calendarToolbar(),
            const SizedBox(height: AppSpacing.md),
            ScheduleCalendar(
              parentScrollController: _pageController,
              classes: classes,
              colors: state.classColors,
              selectedDate: _selectedDate,
              view: _view,
              onSelectDate: (date) => setState(() => _selectedDate = date),
              onTapClass: (course) => _showClass(context, course),
            ),
            const SizedBox(height: AppSpacing.xl),
            _sectionTitle(
              'Class achievements',
              '${classes.length} ${classes.length == 1 ? 'class' : 'classes'}',
            ),
            const SizedBox(height: AppSpacing.md),
            if (state.classesBusy && classes.isEmpty)
              const Center(child: CircularProgressIndicator())
            else if (classes.isEmpty)
              _emptyClasses(context)
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                  mainAxisExtent: 140,
                ),
                itemCount: classes.length,
                itemBuilder: (_, index) {
                  final course = classes[index];
                  return _achievementCard(
                    context,
                    course,
                    state.completionCountFor(course.id),
                  );
                },
              ),
            const SizedBox(height: AppSpacing.xl),
            Container(
              key: _dailyTasksKey,
              child: _sectionTitle(
                'Daily tasks',
                '${tasks.where((task) => task.done).length}/${tasks.length} done',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (tasks.isEmpty)
              Text(
                'Add a class to create personalized daily tasks.',
                style: NaviText.body(14, color: NaviColors.muted),
              )
            else
              _taskList(context, state, tasks),
          ],
        ),
      ),
      // The Add class action sits in its own bar above the tabs so it never
      // covers the calendar.
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _addClassBar(context, classes),
          const NaviBottomNav(active: NaviTab.menu),
        ],
      ),
    );
  }

  Widget _calendarToolbar() => Row(
    children: [
      Expanded(
        child: SegmentedButton<CalendarView>(
          segments: [
            ButtonSegment(
              value: CalendarView.week,
              label: Text('Week', style: _buttonLabel),
            ),
            ButtonSegment(
              value: CalendarView.day,
              label: Text('Day', style: _buttonLabel),
            ),
            ButtonSegment(
              value: CalendarView.agenda,
              label: Text('Agenda', style: _buttonLabel),
            ),
          ],
          selected: {_view},
          showSelectedIcon: false,
          onSelectionChanged: (views) => setState(() => _view = views.first),
          style: SegmentedButton.styleFrom(
            backgroundColor: NaviColors.white,
            foregroundColor: NaviColors.ink,
            selectedBackgroundColor: NaviColors.gold,
            selectedForegroundColor: NaviColors.ink,
            side: const BorderSide(color: NaviColors.ink, width: 2.5),
            visualDensity: VisualDensity.compact,
          ),
        ),
      ),
    ],
  );

  Widget _addClassBar(BuildContext context, List<CourseClass> classes) {
    final today = classes
        .where((course) => course.occursOn(DateTime.now().weekday))
        .length;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      color: NaviColors.shallows,
      child: Row(
        children: [
          Expanded(
            child: Text(
              today == 0
                  ? 'No classes today'
                  : '$today ${today == 1 ? 'class' : 'classes'} today',
              style: NaviText.body(14, color: NaviColors.muted),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            decoration: Sticker.box(
              color: NaviColors.gold,
              radius: 22,
              depth: 4,
            ),
            child: FilledButton.icon(
              onPressed: () => _edit(context),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: NaviColors.ink,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: Text('Add class', style: _buttonLabel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _intro(BuildContext context) => const SharkTip(
    text: 'Complete class-aware tasks to grow your achievements.',
  );

  Widget _sectionTitle(String title, String detail) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(
        child: Text(
          title,
          overflow: TextOverflow.ellipsis,
          style: NaviText.display(22),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Text(detail, style: NaviText.body(14, color: NaviColors.muted)),
    ],
  );

  Widget _emptyClasses(BuildContext context) => GestureDetector(
    onTap: () => _edit(context),
    child: StickerCard(
      color: NaviColors.white,
      padding: const EdgeInsets.all(22),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            const Icon(Icons.school_rounded, size: 38, color: NaviColors.ink),
            const SizedBox(height: 8),
            Text('Add your first class', style: NaviText.display(18)),
            Text(
              'Your tasks, achievements, and nearby places will adapt automatically.',
              textAlign: TextAlign.center,
              style: NaviText.body(14, color: NaviColors.muted),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _achievementCard(BuildContext context, CourseClass course, int count) {
    final progress = count.clamp(0, ClassDetailSheet.goal);
    return GestureDetector(
      onTap: () => _showClass(context, course),
      child: StickerCard(
        color: NaviColors.white,
        depth: 4,
        radius: 20,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  course.isOnline
                      ? Icons.videocam_rounded
                      : Icons.workspace_premium_rounded,
                  size: 20,
                  color: NaviColors.ink,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    course.courseCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NaviText.display(16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              course.courseName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NaviText.body(13, color: NaviColors.muted),
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: XpBar(
                    value: progress / ClassDetailSheet.goal,
                    height: 14,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '$progress/${ClassDetailSheet.goal}',
                  style: NaviText.display(14),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$count ${count == 1 ? 'task' : 'tasks'} completed',
              style: NaviText.body(12, color: NaviColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskList(
    BuildContext context,
    AppState state,
    List<DailyClassTask> tasks,
  ) => StickerCard(
    color: NaviColors.white,
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        for (var index = 0; index < tasks.length; index++) ...[
          ListTile(
            onTap: () => _handleTask(context, state, tasks[index]),
            leading: Checkbox(
              value: tasks[index].done,
              activeColor: NaviColors.ink,
              side: const BorderSide(color: NaviColors.ink, width: 2.5),
              onChanged: (_) => _handleTask(context, state, tasks[index]),
            ),
            title: Text(
              tasks[index].label,
              style: NaviText.body(16).copyWith(
                decoration: tasks[index].done
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            subtitle: tasks[index].kind == 'attend_online'
                ? Text(
                    'Online session: ${_durationLabel(state.onlineSessionDuration(tasks[index].course.id))} / ${_durationLabel(state.onlineSessionRequirement(tasks[index].course))} required',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NaviText.body(13, color: NaviColors.muted),
                  )
                : Text(
                    '${tasks[index].course.startLabel} · ${tasks[index].course.courseName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NaviText.body(13, color: NaviColors.muted),
                  ),
            trailing: tasks[index].done
                ? const Icon(Icons.check_circle_rounded, color: NaviColors.kelp)
                : tasks[index].kind == 'attend_online'
                ? TextButton(
                    onPressed: () async {
                      final id = tasks[index].course.id;
                      if (state.onlineSessionStarted(id)) {
                        _handleTask(context, state, tasks[index]);
                      } else {
                        String? message;
                        try {
                          if (!await state.startOnlineSession(id)) {
                            message =
                                'Start during scheduled class hours (Pacific time).';
                          }
                        } on OnlineAttendanceUnavailable catch (error) {
                          message = error.toString();
                        } catch (_) {
                          message =
                              'Could not start the online session. Try again.';
                        }
                        if (context.mounted && message != null) {
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(message)));
                        }
                      }
                    },
                    child: Text(
                      state.onlineSessionStarted(tasks[index].course.id)
                          ? 'Claim'
                          : 'Start',
                      style: NaviText.display(16),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        dailyTaskRewardLabel(
                          tasks[index].reward,
                          received: false,
                        ),
                        style: NaviText.display(15),
                      ),
                      const SizedBox(width: 4),
                      const GemIcon(),
                    ],
                  ),
          ),
          if (index < tasks.length - 1) const Divider(height: 1, indent: 64),
        ],
      ],
    ),
  );

  Future<void> _handleTask(
    BuildContext context,
    AppState state,
    DailyClassTask task,
  ) async {
    try {
      final result = await state.verifyAndToggleTask(task, _selectedDate);
      final message = switch (result) {
        TaskClaimResult.claimed => null,
        TaskClaimResult.notToday =>
          'Tasks can only be completed on the day they are scheduled.',
        TaskClaimResult.sessionTooShort =>
          'Attend for at least 30 minutes during class hours to earn gems.',
        TaskClaimResult.locationUnavailable =>
          'Turn on location access to check in to this class.',
        TaskClaimResult.tooFar =>
          'You need to be near the class building to complete this task.',
      };
      if (message != null && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update task: $error')),
        );
      }
    }
  }

  String _durationLabel(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
