import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navipet/data/app_state.dart';
import 'package:navipet/data/classes_gateway.dart';
import 'package:navipet/data/course_class.dart';
import 'package:navipet/theme/app_theme.dart';
import 'package:navipet/widgets/class_editor_sheet.dart';
import 'package:navipet/widgets/schedule_calendar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _course = CourseClass(
  id: 'class-1',
  courseCode: 'CECS 453',
  courseName: 'Mobile Apps',
  building: '',
  room: '',
  weekdays: [1, 2, 3, 4, 5, 6, 7],
  startTime: '10:00',
  endTime: '11:15',
  latitude: 33.78,
  longitude: -118.11,
  isOnline: true, // No geocoding request on save.
);

const _input = CourseClassInput(
  courseCode: 'CECS 453',
  courseName: 'Mobile Apps',
  building: 'Online',
  room: '',
  weekdays: [1],
  startTime: '10:00:00',
  endTime: '11:15:00',
  latitude: 33.78,
  longitude: -118.11,
  isOnline: true,
  color: NaviColors.swatchMint,
);

class _FakeAppState extends AppState {
  _FakeAppState([this.saved = const {}]);

  final Map<String, Color> saved;
  CourseClassInput? input;

  @override
  Map<String, Color> get classColors => saved;

  @override
  Future<void> saveClass(CourseClassInput value) async => input = value;
}

class _FakeGateway implements ClassesGateway {
  @override
  Future<List<CourseClass>> listClasses(String accessToken) async => [_course];

  @override
  Future<CourseClass> createClass({
    required String accessToken,
    required CourseClassInput input,
  }) async => _course;

  @override
  Future<CourseClass> updateClass({
    required String accessToken,
    required String classId,
    required CourseClassInput input,
  }) async => _course;

  @override
  Future<void> deleteClass({
    required String accessToken,
    required String classId,
  }) async {}
}

/// An offline signed-in client: inserts return `class-1`, reads return it.
Future<SupabaseClient> _signedIn() async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-key',
    httpClient: MockClient((request) async {
      final classes = request.url.path.endsWith('/classes');
      return http.Response(
        !classes
            ? '[]'
            : request.method == 'POST'
            ? jsonEncode({'id': 'class-1'})
            : jsonEncode([
                {'id': 'class-1', 'weekdays': <int>[]},
              ]),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': 'test-token',
      'token_type': 'bearer',
      'user': {'id': 'user-1', 'aud': 'authenticated', 'created_at': ''},
    }),
  );
  return client;
}

Future<void> _pumpEditor(
  WidgetTester tester,
  AppState state, [
  CourseClass? course = _course,
]) async {
  tester.view.physicalSize = const Size(320, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: Scaffold(body: ClassEditorSheet(course: course)),
      ),
    ),
  );
}

bool _selected(WidgetTester tester, String name) =>
    tester
        .widget<Semantics>(
          find.byWidgetPredicate(
            (widget) => widget is Semantics && widget.properties.label == name,
          ),
        )
        .properties
        .selected ??
    false;

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'MAPBOX_PUBLIC_TOKEN='));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('tapping a swatch saves the class with that color', (
    tester,
  ) async {
    final state = _FakeAppState();
    await _pumpEditor(tester, state);
    // No saved color: the one the online class displays today.
    expect(_selected(tester, 'Blue'), isTrue);

    await tester.tap(find.bySemanticsLabel('Lilac'));
    await tester.pump();
    expect(_selected(tester, 'Lilac'), isTrue);
    expect(_selected(tester, 'Blue'), isFalse);

    await tester.tap(find.text('Save class'));
    await tester.pumpAndSettle();
    expect(state.input?.color, NaviColors.swatchLilac);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new class defaults to Blue', (tester) async {
    await _pumpEditor(tester, _FakeAppState(), null);
    expect(_selected(tester, 'Blue'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing preselects the saved color', (tester) async {
    await _pumpEditor(
      tester,
      _FakeAppState({'class-1': NaviColors.swatchCoral}),
    );
    expect(_selected(tester, 'Coral'), isTrue);
  });

  testWidgets('saving without picking leaves an uncolored class uncolored', (
    tester,
  ) async {
    final state = _FakeAppState();
    await _pumpEditor(tester, state);
    await tester.tap(find.text('Save class'));
    await tester.pumpAndSettle();
    expect(state.input, isNotNull);
    expect(state.input?.color, isNull);
  });

  testWidgets('the unpicked default follows the online switch', (tester) async {
    await _pumpEditor(tester, _FakeAppState());
    expect(_selected(tester, 'Blue'), isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(_selected(tester, 'Sun'), isTrue);
  });

  for (final (path, gateway) in [
    ('gateway', _FakeGateway()),
    ('Supabase', null),
  ]) {
    test('a new class color survives a reload ($path)', () async {
      final client = await _signedIn();
      final state = AppState(supabase: client, classesGateway: gateway);
      await pumpEventQueue();
      await state.saveClass(_input);
      expect(state.classColors, {'class-1': NaviColors.swatchMint});

      final reloaded = AppState(supabase: client, classesGateway: gateway);
      await pumpEventQueue();
      await reloaded.refreshClasses();
      expect(reloaded.classColors, {'class-1': NaviColors.swatchMint});
    });
  }

  for (final view in CalendarView.values) {
    testWidgets('${view.name} view fills the class with its color', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ScheduleCalendar(
                classes: const [_course],
                colors: const {'class-1': NaviColors.swatchLilac},
                today: DateTime(2026, 9, 23),
                selectedDate: DateTime(2026, 9, 23),
                onSelectDate: (_) {},
                onTapClass: (_) {},
                view: view,
              ),
            ),
          ),
        ),
      );
      final key = view == CalendarView.agenda ? 'agenda' : 'class';
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(ValueKey('$key-class-1-3')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, NaviColors.swatchLilac);
      expect(find.byIcon(Icons.videocam_outlined), findsWidgets);
    });
  }
}
