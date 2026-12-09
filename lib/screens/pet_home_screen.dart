import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/course_class.dart';
import '../data/pet_home.dart';
import '../theme/app_theme.dart';
import '../widgets/account_button.dart';
import '../widgets/class_detail_sheet.dart';
import '../widgets/pet_section_navigation.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/pet_outfit_layers.dart';
import '../widgets/sticker.dart';

class PetHomeScreen extends StatefulWidget {
  const PetHomeScreen({super.key});

  @override
  State<PetHomeScreen> createState() => _PetHomeScreenState();
}

class _PetHomeScreenState extends State<PetHomeScreen> {
  bool _refreshFailed = false;
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshFailed = false);
    try {
      await context.read<AppState>().refreshClasses();
    } catch (_) {
      if (mounted) setState(() => _refreshFailed = true);
    }
  }

  void _openGuide(CourseClass course) {
    final room = course.room.trim().toUpperCase();
    final building = course.building.trim().toUpperCase();
    if ((building == 'VEC' || building == 'VIVIAN ENGINEERING CENTER') &&
        room.isNotEmpty) {
      context.push(
        Uri(path: '/buildings/vec', queryParameters: {'room': room}).toString(),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('An indoor map is unavailable for this class.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => petTextScaleCap(_build);

  Widget _build(BuildContext context) {
    final state = context.watch<AppState>();
    final loading = state.classesBusy && state.classes.isEmpty;
    final gems = state.petLoaded ? state.points : null;
    final walletLoading =
        gems == null && state.hasPetBackend && state.petError == null;
    final error =
        state.classesError ??
        (_refreshFailed
            ? 'Could not reach NaviPet. Check your connection and try again.'
            : null);
    final tasks = state.dailyTasks(_now);
    final pendingAttendance =
        tasks
            .where((task) => task.kind == 'attend' && !task.done)
            .map((task) => task.course)
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final upcoming = upcomingClasses(state.classes, _now).firstOrNull;
    final guideCourse =
        pendingAttendance
            .where((course) => course.id == upcoming?.course.id)
            .firstOrNull ??
        pendingAttendance.firstOrNull;
    final next = guideCourse != null && guideCourse.id != upcoming?.course.id
        ? UpcomingClass(guideCourse, _now)
        : upcoming;
    final completions = state.classes.fold<int>(
      0,
      (sum, course) => sum + state.completionCountFor(course.id),
    );
    final message = petMessage(
      loading: loading,
      failed: error != null,
      missions: tasks,
    );

    return Scaffold(
      backgroundColor: NaviColors.shallows,
      body: SafeArea(
        top: false,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 640;
            final scaler = MediaQuery.textScalerOf(context);
            final hudCompact = compact || scaler.scale(1) > 1.5;
            final hudTop = MediaQuery.paddingOf(context).top + 8;
            final hudBottom = hudCompact
                ? hudTop + 64 + math.max(56.0, 28 + scaler.scale(15) * 1.5)
                : hudTop + 64;
            final night = _now.hour < 5 || _now.hour >= 21;
            final evening = _now.hour >= 17 && _now.hour < 21;
            return Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/navipet_background.png',
                    fit: BoxFit.cover,
                    alignment: Alignment.bottomCenter,
                  ),
                ),
                if (night || evening)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: night
                            ? const Color(0xB9001429)
                            : const Color(0x4D0A2940),
                      ),
                    ),
                  ),
                Positioned(
                  top: hudBottom + 8,
                  left: 16,
                  right: 16,
                  child: Center(child: _clock(_now)),
                ),
                Positioned(
                  left: 16,
                  top: hudBottom + 74,
                  child: _calendarShortcut(_now),
                ),
                Positioned(
                  top: hudTop,
                  left: 16,
                  right: 16,
                  child: _hud(
                    PetLevel(completions),
                    gems: gems,
                    walletLoading: walletLoading,
                    compact: hudCompact,
                  ),
                ),
                Positioned(
                  // Bottom-anchored so the shark's feet stay on the rug whatever
                  // the bubble height or text scale.
                  bottom:
                      constraints.maxHeight -
                      petRugRect(constraints.biggest).center.dy,
                  left: 0,
                  right: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 230),
                        child: _messageBubble(message),
                      ),
                      const SizedBox(height: 8),
                      _mascot(compact: compact),
                    ],
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: _todayCard(
                    loading: loading,
                    error: error,
                    next: next,
                    guideCourse: guideCourse,
                  ),
                ),
                Positioned(
                  right: 12,
                  top: constraints.maxHeight * .52,
                  child: PetSectionSideNavigation(active: PetSectionTab.home),
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: const NaviBottomNav(active: NaviTab.pets),
    );
  }

  Widget _hud(
    PetLevel level, {
    required int? gems,
    required bool walletLoading,
    required bool compact,
  }) {
    final wallet = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _gems(gems, walletLoading),
        const SizedBox(width: 8),
        const AccountButton(),
      ],
    );
    if (compact) {
      return Column(
        children: [
          Row(children: [const Spacer(), wallet]),
          const SizedBox(height: 8),
          _levelChip(level, showBar: false),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: _levelChip(level)),
        const SizedBox(width: 8),
        wallet,
      ],
    );
  }

  // The XP bar is dropped in the compact HUD so large text still fits.
  Widget _levelChip(PetLevel level, {bool showBar = true}) => Semantics(
    container: true,
    label:
        'Level ${level.level}, ${level.current} of ${PetLevel.perLevel} '
        'verified class completions to the next level',
    value: '${level.current} of ${PetLevel.perLevel}',
    child: Container(
      key: const ValueKey('pet-level'),
      constraints: const BoxConstraints(minHeight: 56),
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: _hudDecoration(),
      child: ExcludeSemantics(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'NaviPet · Lv ${level.level}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NaviText.display(16),
                  ),
                ),
                Text(
                  '${level.current} / ${PetLevel.perLevel}',
                  style: NaviText.display(12, weight: FontWeight.w600),
                ),
              ],
            ),
            if (showBar) ...[
              const SizedBox(height: 4),
              XpBar(value: level.progress, height: 14),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _gems(int? gems, bool loading) => Semantics(
    label: loading
        ? 'Gems loading'
        : gems == null
        ? 'Gems unavailable'
        : '$gems gems',
    button: true,
    hint: 'Tap to refresh gems',
    child: InkWell(
      onTap: () => context.read<AppState>().refreshPetScreenOnTap(),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: _hudDecoration(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const GemIcon(),
            const SizedBox(width: 5),
            if (loading)
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Text(gems?.toString() ?? '—', style: NaviText.display(16)),
          ],
        ),
      ),
    ),
  );

  BoxDecoration _hudDecoration() =>
      Sticker.box(color: NaviColors.paper, radius: 20, depth: 3);

  Widget _mascot({required bool compact}) {
    final height = compact ? 150.0 : 184.0;
    return Semantics(
      button: true,
      label: 'NaviPet shark',
      hint: 'Tap to refresh gems',
      child: GestureDetector(
        onTap: () => context.read<AppState>().refreshPetScreenOnTap(),
        child: SizedBox.square(
          key: const ValueKey('pet-mascot'),
          dimension: height,
          child: _FloatingPet(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _BlinkingPet(height: height),
                PetHomeOutfit(userId: context.watch<AppState>().activeUser?.id),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _messageBubble(String message) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: NaviColors.white,
      border: Border.all(color: NaviColors.ink, width: Sticker.border),
      borderRadius: BorderRadius.circular(18),
      boxShadow: Sticker.shadow(3),
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: NaviText.body(14, height: 1.25),
    ),
  );

  Widget _clock(DateTime now) => Container(
    width: 150,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: NaviColors.ink,
      border: Border.all(color: NaviColors.white, width: 2),
      borderRadius: BorderRadius.circular(14),
      boxShadow: Sticker.shadow(3),
    ),
    child: Column(
      children: [
        Text(
          _digitalTime(now),
          key: const ValueKey('pet-digital-clock'),
          style: NaviText.display(20, color: NaviColors.gold).copyWith(
            letterSpacing: 1.5,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          _timeOfDayLabel(now),
          style: NaviText.display(
            10,
            weight: FontWeight.w600,
            color: NaviColors.white,
          ).copyWith(letterSpacing: 1),
        ),
      ],
    ),
  );

  Widget _calendarShortcut(DateTime now) => Semantics(
    button: true,
    label: "Open today's daily tasks in the calendar",
    child: GestureDetector(
      key: const ValueKey('pet-calendar-shortcut'),
      onTap: () => context.push('/checklist?focus=daily'),
      child: Container(
        width: 100,
        margin: const EdgeInsets.only(bottom: 4),
        clipBehavior: Clip.antiAlias,
        decoration: Sticker.box(color: NaviColors.paper, radius: 16, depth: 4),
        child: Column(
          children: [
            Container(height: 8, color: NaviColors.coral),
            const SizedBox(height: 5),
            Text(
              '${_weekdayShort(now.weekday)}  ${now.day}',
              style: NaviText.display(12),
            ),
            const SizedBox(height: 4),
            const Icon(
              Icons.check_circle_rounded,
              color: NaviColors.kelp,
              size: 24,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                "TODAY'S TASKS",
                textAlign: TextAlign.center,
                style: NaviText.display(9).copyWith(letterSpacing: .3),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  String _digitalTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '$hour:${time.minute.toString().padLeft(2, '0')} '
        '${time.hour < 12 ? 'AM' : 'PM'}';
  }

  String _timeOfDayLabel(DateTime time) => switch (time.hour) {
    >= 5 && < 12 => 'MORNING',
    >= 12 && < 17 => 'AFTERNOON',
    >= 17 && < 21 => 'EVENING',
    _ => 'NIGHT',
  };

  String _weekdayShort(int weekday) =>
      const ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'][weekday - 1];

  Widget _todayCard({
    required bool loading,
    required String? error,
    required UpcomingClass? next,
    required CourseClass? guideCourse,
  }) {
    if (loading) {
      return _card(
        Row(
          children: [
            const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Checking your schedule...',
                style: NaviText.body(15),
              ),
            ),
          ],
        ),
      );
    }
    if (error != null) {
      return _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Couldn't load your classes. $error",
              style: NaviText.body(14, color: NaviColors.danger),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: NaviColors.ink),
                onPressed: _refresh,
                child: const Text('Retry'),
              ),
            ),
            if (next != null)
              Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(next.course.courseCode),
                  subtitle: Text(next.course.locationLabel),
                  onTap: () => showClassDetailSheet(context, next.course),
                  trailing: guideCourse == null
                      ? null
                      : _petButton(
                          label: 'Guide',
                          onPressed: () => _openGuide(guideCourse),
                        ),
                ),
              ),
          ],
        ),
      );
    }
    if (next == null) {
      return _card(
        Row(
          children: [
            const Icon(Icons.event_available_rounded, color: NaviColors.ink),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No upcoming classes this week.',
                style: NaviText.body(15),
              ),
            ),
          ],
        ),
      );
    }

    final now = DateTime.now();
    final course = next.course;
    return _card(
      _infoWithAction(
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => showClassDetailSheet(context, course),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: NaviColors.swatchSun,
                  border: Border.all(color: NaviColors.ink, width: 2.5),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.location_on_outlined,
                  color: NaviColors.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${upcomingDayLabel(next.start, now)} · ${course.startLabel}',
                        style: NaviText.body(12, color: NaviColors.muted),
                      ),
                      Text(
                        '${course.courseCode} · ${course.locationLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NaviText.display(16, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        guideCourse == null
            ? null
            : _petButton(
                label: 'Guide',
                onPressed: () => _openGuide(guideCourse),
              ),
      ),
      onTap: () => showClassDetailSheet(context, course),
      semanticLabel: 'Open ${course.courseCode} class details',
    );
  }

  // Stacks the action under the text at large text scales, where a
  // side-by-side row leaves the text only a few pixels wide.
  Widget _infoWithAction(Widget info, Widget? action) => action == null
      ? info
      : MediaQuery.textScalerOf(context).scale(1) > 1.5
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [info, const SizedBox(height: 8), action],
        )
      : Row(
          children: [
            Expanded(child: info),
            const SizedBox(width: 8),
            action,
          ],
        );

  Widget _card(Widget child, {VoidCallback? onTap, String? semanticLabel}) =>
      Semantics(
        button: onTap != null,
        label: semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            key: const ValueKey('pet-today-card'),
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.all(12),
            decoration: Sticker.box(color: NaviColors.paper, radius: 22),
            child: child,
          ),
        ),
      );

  Widget _petButton({required String label, required VoidCallback onPressed}) =>
      StickerButton(
        label: label,
        onPressed: onPressed,
        height: 48,
        fontSize: 17,
        radius: 16,
        expand: false,
      );
}

class _FloatingPet extends StatefulWidget {
  const _FloatingPet({required this.child});

  final Widget child;

  @override
  State<_FloatingPet> createState() => _FloatingPetState();
}

class _FloatingPetState extends State<_FloatingPet> {
  bool _forward = true;
  Timer? _pause;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _forward ? 1 : 0),
      duration: const Duration(milliseconds: 5000),
      onEnd: () {
        _pause = Timer(const Duration(milliseconds: 150), () {
          if (mounted) setState(() => _forward = !_forward);
        });
      },
      builder: (context, value, child) {
        final progress = _forward ? value : 1 - value;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: Offset(0, math.sin(progress * math.pi * 2) * 5),
              child: child,
            ),
            IgnorePointer(
              child: CustomPaint(painter: _PetBubblesPainter(progress)),
            ),
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _PetBubblesPainter extends CustomPainter {
  const _PetBubblesPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    for (final phase in const [0.0, .17, .34, .51, .68, .85]) {
      final life = (progress + phase) % 1;
      final opacity = math.sin(life * math.pi) * .9;
      final center = Offset(
        size.width * (.19 - life * .11) + math.sin(life * 7 + phase * 9) * 4,
        size.height * (.52 - life * .50),
      );
      final radius = 4 + life * 4;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0xFFBCEEFF).withValues(alpha: opacity * .38),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.white.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PetBubblesPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _BlinkingPet extends StatefulWidget {
  const _BlinkingPet({required this.height});
  final double height;

  @override
  State<_BlinkingPet> createState() => _BlinkingPetState();
}

class _BlinkingPetState extends State<_BlinkingPet> {
  Timer? _timer;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
  }

  void _scheduleBlink() {
    _timer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _closed = true);
      _timer = Timer(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        setState(() => _closed = false);
        _scheduleBlink();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final closed = _closed && !MediaQuery.disableAnimationsOf(context);
    final physicalSize =
        (widget.height * MediaQuery.devicePixelRatioOf(context)).ceil();
    final cacheWidth = physicalSize < 1080 ? physicalSize : null;
    const duration = Duration(milliseconds: 60);
    return SizedBox.square(
      dimension: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/navipet-open.png',
            cacheWidth: cacheWidth,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
          AnimatedOpacity(
            opacity: closed ? 1 : 0,
            duration: duration,
            child: Image.asset(
              'assets/images/navipet-blink.png',
              cacheWidth: cacheWidth,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Anchor for the shark in the lower part of the underwater scene.
Rect petRugRect(Size room) => Rect.fromCenter(
  center: Offset(room.width / 2, room.height * .68 + 54),
  width: room.width * .7,
  height: 56,
);
