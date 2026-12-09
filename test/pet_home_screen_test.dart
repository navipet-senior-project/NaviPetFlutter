import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:navipet/data/app_state.dart';
import 'package:navipet/data/course_class.dart';
import 'package:navipet/data/navigation_flow_controller.dart';
import 'package:navipet/data/user_account.dart';
import 'package:navipet/screens/pet_customization_screen.dart';
import 'package:navipet/screens/pet_home_screen.dart';
import 'package:navipet/screens/pet_pack_screen.dart';
import 'package:navipet/screens/pet_quests_screen.dart';
import 'package:navipet/widgets/bottom_nav_bar.dart';
import 'package:provider/provider.dart';

import 'support/flow_fakes.dart' as harness;

const _everyDay = [1, 2, 3, 4, 5, 6, 7];

const _inPerson = CourseClass(
  id: '1',
  courseCode: 'CECS 491A',
  courseName: 'Senior Project',
  building: 'Vivian Engineering Center',
  room: '308',
  weekdays: _everyDay,
  startTime: '10:00',
  endTime: '11:15',
  latitude: 33.78,
  longitude: -118.11,
);

const _online = CourseClass(
  id: '2',
  courseCode: 'CECS 453',
  courseName: 'Mobile Apps',
  building: '',
  room: '',
  weekdays: _everyDay,
  startTime: '13:00',
  endTime: '14:15',
  latitude: 33.78,
  longitude: -118.11,
  isOnline: true,
);

class _FakeAppState extends AppState {
  _FakeAppState({
    List<CourseClass> fakeClasses = const [_inPerson, _online],
    this.busy = false,
    this.error,
    this.refreshThrows = false,
    this.claimResult = TaskClaimResult.claimed,
    this.onlineRunning = false,
  }) : _classes = fakeClasses;

  final List<CourseClass> _classes;
  final bool busy;
  final String? error;
  final bool refreshThrows;
  final TaskClaimResult claimResult;
  bool onlineRunning;
  int _durationReads = 0;

  int refreshes = 0;
  int claims = 0;

  @override
  bool get isAuthenticated => true;

  @override
  UserAccount? get activeUser => const UserAccount(
    id: 'user',
    name: 'Alex',
    email: 'alex@example.com',
    avatarColor: Color(0xFF002B5B),
    gems: 0,
    level: 1,
  );

  @override
  List<CourseClass> get classes => _classes;

  @override
  bool get classesBusy => busy;

  @override
  String? get classesError => error;

  @override
  int get points => 120;

  @override
  bool get petLoaded => true;

  @override
  int completionCountFor(String classId) => classId == '1' ? 7 : 0;

  @override
  bool get hasRunningOnlineSession => onlineRunning;

  @override
  bool onlineSessionRunning(String classId) => onlineRunning && classId == '2';

  @override
  Duration onlineSessionDuration(String classId) =>
      Duration(seconds: ++_durationReads);

  @override
  Duration onlineSessionRequirement(CourseClass course) =>
      const Duration(minutes: 30);

  @override
  Future<bool> startOnlineSession(String classId) async {
    onlineRunning = true;
    notifyListeners();
    return true;
  }

  @override
  List<DailyClassTask> dailyTasks([DateTime? day]) => [
    for (final course in _classes)
      DailyClassTask(
        course: course,
        kind: course.isOnline ? 'attend_online' : 'attend',
        label: course.isOnline
            ? 'Attend ${course.courseCode} online'
            : 'Go to ${course.locationLabel} for ${course.courseCode}',
        reward: course.isOnline ? 5 : 10,
        done: false,
      ),
  ];

  @override
  Future<void> refreshClasses() async {
    refreshes++;
    if (refreshThrows) throw Exception('offline');
  }

  @override
  Future<TaskClaimResult> verifyAndToggleTask(
    DailyClassTask task,
    DateTime date,
  ) async {
    claims++;
    return claimResult;
  }
}

GoRouter _router({String initialLocation = '/pet?from=/checklist'}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: '/pet',
      builder: (context, state) => const PetHomeScreen(),
      routes: [
        GoRoute(
          path: 'pack',
          builder: (context, state) => const PetPackScreen(),
        ),
        GoRoute(
          path: 'shop',
          builder: (context, state) => const PetCustomizationScreen(),
        ),
        GoRoute(
          path: 'quests',
          builder: (context, state) => const PetQuestsScreen(),
        ),
      ],
    ),
    GoRoute(
      path: '/checklist',
      builder: (context, state) => Scaffold(
        body: const Text('checklist page'),
        bottomNavigationBar: const NaviBottomNav(active: NaviTab.menu),
      ),
    ),
    GoRoute(
      path: '/buildings/vec',
      builder: (context, state) => Scaffold(
        body: Text('Indoor room ${state.uri.queryParameters['room']}'),
      ),
    ),
    GoRoute(
      path: '/map',
      builder: (context, state) => Scaffold(body: const Text('map page')),
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  _FakeAppState state, {
  GoRouter? router,
  NavigationFlowController? flow,
  Size size = const Size(390, 844),
  double textScale = 1,
  double devicePixelRatio = 1,
  bool? disableAnimations,
  String? fontFamily,
}) async {
  tester.view.physicalSize = size * devicePixelRatio;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
  final config = router ?? _router();
  addTearDown(config.dispose);
  addTearDown(state.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: state),
        ChangeNotifierProvider.value(value: flow ?? harness.build()),
      ],
      child: MaterialApp.router(
        theme: ThemeData(fontFamily: fontFamily),
        routerConfig: config,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('Pet Home decodes both shark frames at device-pixel size', (
    tester,
  ) async {
    final mascot = find.byKey(const ValueKey('pet-mascot'));
    final frames = find.descendant(of: mascot, matching: find.byType(Image));
    for (final (size, ratio, expectedWidth) in [
      (const Size(390, 844), 3.0, 552),
      (const Size(320, 568), 2.75, 413),
      (const Size(390, 844), 6.0, 1080),
    ]) {
      await tester.runAsync(() async {
        await _pump(
          tester,
          _FakeAppState(),
          size: size,
          devicePixelRatio: ratio,
        );
        for (final element in frames.evaluate()) {
          await precacheImage((element.widget as Image).image, element);
        }
      });
      await tester.pump();

      final decoded = tester.widgetList<RawImage>(
        find.descendant(of: mascot, matching: find.byType(RawImage)),
      );
      expect(decoded, hasLength(2));
      expect(
        decoded.map((raw) => (raw.image?.width, raw.image?.height)),
        everyElement((expectedWidth, expectedWidth)),
      );
      expect(decoded.map((frame) => frame.fit), everyElement(BoxFit.contain));
    }
  });

  testWidgets('Pet Home blinks only when animations are enabled', (
    tester,
  ) async {
    final blink = find.descendant(
      of: find.byKey(const ValueKey('pet-mascot')),
      matching: find.byType(AnimatedOpacity),
    );

    for (final disableAnimations in [false, true]) {
      await _pump(
        tester,
        _FakeAppState(),
        disableAnimations: disableAnimations,
      );
      expect(tester.widget<AnimatedOpacity>(blink).opacity, 0);
      await tester.pump(const Duration(seconds: 4));
      expect(
        tester.widget<AnimatedOpacity>(blink).opacity,
        disableAnimations ? 0 : 1,
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.widget<AnimatedOpacity>(blink).opacity, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('Pet Home shows the shark, progress, gems, class and Guide', (
    tester,
  ) async {
    await _pump(tester, _FakeAppState(fakeClasses: const [_inPerson]));

    expect(find.byType(PetHomeScreen), findsOneWidget);
    expect(find.text('NaviPet · Lv 2'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.bySemanticsLabel('NaviPet shark'), findsOneWidget);
    expect(find.text("Today's quests"), findsNothing);
    expect(
      find.text('CECS 491A · Vivian Engineering Center 308'),
      findsOneWidget,
    );
    expect(find.text('Guide'), findsOneWidget);
    for (final tab in ['Pack', 'Shop']) {
      expect(find.byKey(ValueKey('pet-tab-$tab')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('pet-tab-Quests')), findsNothing);
    expect(find.byKey(const ValueKey('pet-tab-Home')), findsNothing);
    expect(find.byKey(const ValueKey('nav-Calendar')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Pet')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Locations')), findsOneWidget);
  });

  testWidgets('tapping the next-class icon opens class details', (
    tester,
  ) async {
    await _pump(tester, _FakeAppState(fakeClasses: const [_inPerson]));
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('pet-today-card')),
        matching: find.byIcon(Icons.location_on_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Senior Project'), findsOneWidget);
  });

  testWidgets('tapping next-class card padding opens class details', (
    tester,
  ) async {
    await _pump(tester, _FakeAppState(fakeClasses: const [_inPerson]));
    final card = tester.getRect(find.byKey(const ValueKey('pet-today-card')));
    await tester.tapAt(Offset(card.left + 6, card.top + 6));
    await tester.pumpAndSettle();
    expect(find.text('Senior Project'), findsOneWidget);
  });

  testWidgets('The shark stays clear of the HUD and today card', (
    tester,
  ) async {
    for (final (size, scale) in [
      (const Size(390, 844), 1.0),
      (const Size(375, 667), 1.0),
      (const Size(320, 568), 2.0),
    ]) {
      await _pump(tester, _FakeAppState(), size: size, textScale: scale);
      final room = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  'assets/images/navipet_background.png',
        ),
      );
      final rug = petRugRect(room.size).shift(room.topLeft);
      final mascot = tester.getRect(find.byKey(const ValueKey('pet-mascot')));
      final hudBottom = tester
          .getRect(find.byKey(const ValueKey('pet-level')))
          .bottom;
      final card = tester.getRect(find.byKey(const ValueKey('pet-today-card')));
      final reason = '$size x$scale';

      expect(rug.contains(mascot.bottomCenter), isTrue, reason: reason);
      expect(
        tester.getRect(find.text("2 tasks left today. Let's go!")).top,
        greaterThan(hudBottom),
        reason: reason,
      );
      // The card must never grow up over the HUD and its back button.
      expect(card.top, greaterThan(hudBottom), reason: reason);
      // At 2x text the taller card may cover the shark's feet; at default text
      // it must not.
      if (scale == 1) {
        expect(mascot.bottom, lessThan(card.top), reason: reason);
      }
    }
  });

  testWidgets('Home displays loading, empty and retry states', (tester) async {
    await _pump(tester, _FakeAppState(fakeClasses: const [], busy: true));
    expect(find.text('Checking your schedule...'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    await _pump(tester, _FakeAppState(fakeClasses: const []));
    expect(find.text('No upcoming classes this week.'), findsOneWidget);
    expect(find.text('Add class'), findsNothing);
    expect(find.text('Calendar'), findsOneWidget);

    final failedRefresh = _FakeAppState(
      fakeClasses: const [],
      error: 'Server down',
      refreshThrows: true,
    );
    await _pump(tester, failedRefresh);
    expect(find.textContaining("Couldn't load your classes"), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(failedRefresh.refreshes, 1);

    await _pump(
      tester,
      _FakeAppState(
        fakeClasses: const [_inPerson],
        error: 'Temporary connection issue',
      ),
    );
    expect(find.text('CECS 491A'), findsOneWidget);
    expect(find.text('Guide'), findsOneWidget);
    expect(find.textContaining('Temporary connection issue'), findsOneWidget);
  });

  testWidgets('Guide opens the daily class room on the indoor map', (
    tester,
  ) async {
    await _pump(tester, _FakeAppState(fakeClasses: const [_inPerson]));

    await tester.tap(find.text('Guide'));
    await tester.pumpAndSettle();

    expect(find.text('Indoor room 308'), findsOneWidget);
  });

  testWidgets('Quests owns missions, details, check-in and inline errors', (
    tester,
  ) async {
    final state = _FakeAppState(
      claimResult: TaskClaimResult.locationUnavailable,
    );
    final router = _router(initialLocation: '/pet/quests?from=/checklist');
    await _pump(tester, state, router: router);

    expect(find.text("Today's quests"), findsOneWidget);
    expect(
      find.text('Go to Vivian Engineering Center 308 for CECS 491A'),
      findsOneWidget,
    );
    expect(find.text('Reward received'), findsNothing);
    expect(
      find.textContaining('A campus check-in is not proof of class attendance'),
      findsOneWidget,
    );

    await tester.tap(
      find.text('Go to Vivian Engineering Center 308 for CECS 491A'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('10:00 AM'), findsWidgets);
    expect(find.text('Reward: 10 gems'), findsOneWidget);
    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('quest-action-1-attend')));
    await tester.pumpAndSettle();
    expect(state.claims, 1);
    expect(
      find.text('Turn on location access to check in to this class.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('running online quest duration redraws each second', (
    tester,
  ) async {
    final state = _FakeAppState(onlineRunning: true);
    await _pump(tester, state, router: _router(initialLocation: '/pet/quests'));
    expect(find.textContaining('Online session: 0:01'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Online session: 0:02'), findsOneWidget);
  });

  testWidgets('online quest starts from its normal Start action', (
    tester,
  ) async {
    final state = _FakeAppState();
    await _pump(tester, state, router: _router(initialLocation: '/pet/quests'));

    final action = find.byKey(const ValueKey('quest-action-2-attend_online'));
    expect(
      find.descendant(of: action, matching: find.text('Start')),
      findsOneWidget,
    );
    await tester.tap(action);
    await tester.pump();

    expect(state.onlineRunning, isTrue);
    expect(
      find.descendant(of: action, matching: find.text('Claim')),
      findsOneWidget,
    );
  });

  testWidgets('Quests loading, error and empty states stay in the section', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeAppState(fakeClasses: const [], busy: true),
      router: _router(initialLocation: '/pet/quests'),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await _pump(
      tester,
      _FakeAppState(fakeClasses: const [], error: 'Server down'),
      router: _router(initialLocation: '/pet/quests'),
    );
    expect(find.textContaining("Couldn't load today's quests"), findsOneWidget);

    await _pump(
      tester,
      _FakeAppState(fakeClasses: const []),
      router: _router(initialLocation: '/pet/quests'),
    );
    expect(
      find.text('No quests yet. Your class quests will appear here.'),
      findsOneWidget,
    );
    expect(find.text('Open Calendar'), findsNothing);
  });

  testWidgets('Pet back returns to the main tab and nav switches sections', (
    tester,
  ) async {
    final state = _FakeAppState();
    final router = _router(initialLocation: '/pet?from=/checklist');
    await _pump(tester, state, router: router);

    await tester.tap(find.byKey(const ValueKey('pet-tab-Pack')));
    await tester.pumpAndSettle();
    expect(find.byType(PetPackScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back to Pet Home'));
    await tester.pumpAndSettle();
    expect(find.byType(PetHomeScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-Calendar')));
    await tester.pumpAndSettle();
    expect(find.text('checklist page'), findsOneWidget);
  });

  testWidgets('main Pet button preserves its Calendar return path', (
    tester,
  ) async {
    final router = _router(initialLocation: '/checklist');
    await _pump(tester, _FakeAppState(), router: router);

    await tester.tap(find.byKey(const ValueKey('nav-Pet')));
    await tester.pumpAndSettle();
    expect(find.byType(PetHomeScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pet-tab-Pack')));
    await tester.pumpAndSettle();
    expect(find.byType(PetPackScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('checklist page'), findsOneWidget);
  });

  testWidgets('Pet section meets accessibility and fits small 2x screens', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _FakeAppState());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();

    for (final location in ['/pet', '/pet/pack', '/pet/shop', '/pet/quests']) {
      await _pump(
        tester,
        _FakeAppState(),
        router: _router(initialLocation: '$location?from=/checklist'),
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull, reason: location);
    }
  });

  testWidgets('Pet section does not overflow at the largest text sizes', (
    tester,
  ) async {
    // The app font, not the test font: its taller lines are what overflowed.
    await (FontLoader('Plus Jakarta Sans')..addFont(
          rootBundle.load('assets/fonts/PlusJakartaSans-Variable.ttf'),
        ))
        .load();
    for (final size in [const Size(320, 568), const Size(402, 874)]) {
      for (final scale in [2.0, 2.35, 3.12]) {
        for (final tab in ['', '/pack', '/shop', '/quests']) {
          await _pump(
            tester,
            _FakeAppState(),
            router: _router(initialLocation: '/pet$tab?from=/checklist'),
            size: size,
            textScale: scale,
            fontFamily: 'Plus Jakarta Sans',
          );
          expect(tester.takeException(), isNull, reason: '$tab $size $scale');
          if (tab.isEmpty) {
            // Floating actions remain compact and equal-sized at large text.
            for (final shortcut in ['Pack', 'Shop']) {
              expect(
                tester.getSize(find.byKey(ValueKey('pet-tab-$shortcut'))),
                const Size(48, 48),
              );
            }
          } else {
            for (final shortcut in ['Pack', 'Shop']) {
              expect(
                find.byKey(ValueKey('pet-tab-$shortcut')),
                findsNothing,
                reason: 'Shortcuts only appear on Pet Home: $tab $size $scale',
              );
            }
          }
        }
      }
    }
  });

  testWidgets('clock and calendar follow the pet layout sketch', (
    tester,
  ) async {
    await (FontLoader('Plus Jakarta Sans')..addFont(
          rootBundle.load('assets/fonts/PlusJakartaSans-Variable.ttf'),
        ))
        .load();
    for (final (size, scale) in [
      (const Size(440, 956), 2.35),
      (const Size(393, 852), 2.0),
      (const Size(320, 568), 2.0),
      (const Size(375, 667), 1.0),
    ]) {
      tester.view.padding = const FakeViewPadding(top: 59);
      await _pump(
        tester,
        _FakeAppState(),
        size: size,
        textScale: scale,
        fontFamily: 'Plus Jakarta Sans',
      );
      final room = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  'assets/images/navipet_background.png',
        ),
      );
      final clock = tester.getRect(
        find.byKey(const ValueKey('pet-digital-clock')),
      );
      final calendar = tester.getRect(
        find.byKey(const ValueKey('pet-calendar-shortcut')),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('pet-level'))).bottom,
        lessThan(clock.top),
        reason: '$size x$scale',
      );
      expect(
        clock.center.dx,
        closeTo(room.center.dx, 1),
        reason: '$size x$scale',
      );
      expect(calendar.left, lessThan(room.center.dx), reason: '$size x$scale');
      expect(calendar.top, greaterThan(clock.top), reason: '$size x$scale');
    }
  });
}
