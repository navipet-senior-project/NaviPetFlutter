import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navipet/data/app_state.dart';
import 'package:navipet/data/campus_place.dart';
import 'package:navipet/data/classes_gateway.dart';
import 'package:navipet/data/course_class.dart';
import 'package:navipet/data/navigation_flow_controller.dart';
import 'package:navipet/data/navigation_models.dart';
import 'package:navipet/widgets/class_editor_sheet.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/flow_fakes.dart' as flow_fakes;

class _BuildingSearch extends flow_fakes.FakeSearchGateway {
  final queries = <String>[];
  bool offline = false;

  @override
  Future<List<CampusPlace>> autocomplete(
    String query, {
    NavigationCoordinate? proximity,
    int limit = 10,
  }) async {
    queries.add(query);
    if (offline) {
      throw const CampusSearchException(
        failure: CampusSearchFailure.offline,
        message: 'Offline',
      );
    }
    return const [
      flow_fakes.horn,
      CampusPlace(
        id: 'room',
        type: CampusDestinationType.room,
        title: 'Horn Center 101',
        subtitle: 'Floor 1',
        source: 'csulb',
      ),
    ];
  }
}

const _legacyCourse = CourseClass(
  id: 'class-1',
  courseCode: 'CECS 453',
  courseName: 'Mobile Apps',
  building: 'Online',
  room: '',
  weekdays: [1],
  startTime: '05:59',
  endTime: '07:00',
  latitude: 33.78,
  longitude: -118.11,
  isOnline: true,
);

class _FakeAppState extends AppState {
  _FakeAppState({this.saveError, this.deleteError, this.pending});

  final Object? saveError;
  final Object? deleteError;
  final Future<void>? pending;
  CourseClassInput? saved;
  String? deletedId;

  @override
  Future<void> saveClass(CourseClassInput input) async {
    saved = input;
    await pending;
    if (saveError case final error?) throw error;
  }

  @override
  Future<void> deleteClass(String id) async {
    deletedId = id;
    if (deleteError case final error?) throw error;
  }
}

Future<void> _openEditor(
  WidgetTester tester,
  AppState state, {
  CourseClass? course,
  NavigationFlowController? flow,
  bool online = true,
}) async {
  addTearDown(state.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: state),
        if (flow != null) ChangeNotifierProvider.value(value: flow),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showClassEditorSheet(context, course),
              child: const Text('Open editor'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, find.text('Open editor'));
  if (course == null && online) {
    await _tap(tester, find.text('Online class'));
    await tester.enterText(find.byType(TextFormField), 'Mobile Apps');
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _setTime(WidgetTester tester, String label, String time) async {
  final tile = find.widgetWithText(ListTile, label);
  await _tap(
    tester,
    find.descendant(of: tile, matching: find.byType(TextButton)),
  );
  await _tap(tester, find.byTooltip('Switch to text input mode'));
  final inputs = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextField),
  );
  final [hour, minute] = time.split(':');
  await tester.enterText(inputs.first, hour);
  await tester.enterText(inputs.last, minute);
  await _tap(tester, find.text('OK'));
}

void _expectError(String message) {
  final dialog = find.byType(AlertDialog);
  expect(
    find.descendant(of: dialog, matching: find.text(message)),
    findsOneWidget,
  );
  expect(find.text('OK').hitTestable(), findsOneWidget);
  expect(find.byType(ClassEditorSheet), findsOneWidget);
}

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'MAPBOX_PUBLIC_TOKEN='));

  for (final offline in [false, true]) {
    testWidgets(
      offline
          ? 'keeps manual building entry when campus search is offline'
          : 'fills the building and saves its campus coordinates',
      (tester) async {
        final state = _FakeAppState();
        final search = _BuildingSearch()..offline = offline;
        final flow = flow_fakes.build(search: search);
        addTearDown(flow.dispose);
        await _openEditor(tester, state, flow: flow, online: false);

        final code = find.widgetWithText(TextFormField, 'Course code');
        final name = find.widgetWithText(TextFormField, 'Class name');
        final building = find.widgetWithText(
          TextFormField,
          'Building or address',
        );
        await tester.enterText(code, 'CECS 453');
        await tester.enterText(name, 'Mobile Apps');
        await tester.enterText(building, 'Ho');
        await tester.enterText(building, 'Horn');
        await tester.pump(const Duration(milliseconds: 275));
        await tester.pumpAndSettle();

        expect(search.queries, ['Horn']);
        expect(find.text('Horn Center 101'), findsNothing);
        if (offline) {
          expect(find.textContaining('Enter it manually'), findsOneWidget);
        } else {
          await _tap(tester, find.text('Horn Center'));
          expect(
            tester.widget<TextFormField>(building).controller?.text,
            'Horn Center',
          );
        }

        await _tap(tester, find.text('M'));
        await _tap(tester, find.text('Save class'));

        expect(state.saved?.building, offline ? 'Horn' : 'Horn Center');
        if (!offline) {
          expect(state.saved?.latitude, flow_fakes.hornCoordinate.latitude);
          expect(state.saved?.longitude, flow_fakes.hornCoordinate.longitude);
        }
        expect(find.byType(ClassEditorSheet), findsNothing);
      },
    );
  }

  const fallback = 'Could not save class. Please try again.';
  for (final (name, error, message) in [
    (
      'Supabase overlap',
      const PostgrestException(
        code: '23P01',
        message: 'Class time overlaps another class.',
        details: 'Internal database details',
      ),
      'Class time overlaps another class.',
    ),
    (
      'Supabase check violation',
      const PostgrestException(
        code: '23514',
        message: 'Class time violates a check.',
        details: 'Internal database details',
      ),
      'Class time violates a check.',
    ),
    (
      'classes API rejection',
      const ClassesApiException(
        message: 'Class could not be updated.',
        statusCode: 422,
      ),
      'Class could not be updated.',
    ),
    (
      'other Supabase error',
      const PostgrestException(
        code: '42501',
        message: 'Internal database details',
      ),
      fallback,
    ),
    ('unexpected error', StateError('Internal database details'), fallback),
  ]) {
    testWidgets('shows $name above the open sheet', (tester) async {
      final state = _FakeAppState(saveError: error);
      await _openEditor(tester, state);
      await _tap(tester, find.text('M'));
      await _tap(tester, find.text('Save class'));

      expect(state.saved, isNotNull);
      _expectError(message);
      expect(find.textContaining('Internal database details'), findsNothing);
      await _tap(tester, find.text('OK'));
      expect(find.text('Save class').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('shows a save failure that arrives after the sheet is closed', (
    tester,
  ) async {
    final write = Completer<void>();
    final state = _FakeAppState(pending: write.future);
    await _openEditor(tester, state);
    await _tap(tester, find.text('M'));
    await tester.ensureVisible(find.text('Save class'));
    await tester.tap(find.text('Save class'));
    await tester.pump();
    Navigator.of(tester.element(find.byType(ClassEditorSheet))).pop();
    // The saving spinner never settles, so advance past the close animation.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ClassEditorSheet), findsNothing);

    write.completeError(StateError('Internal details'));
    await tester.pumpAndSettle();

    expect(find.text(fallback), findsOneWidget);
  });

  testWidgets('shows a delete failure above the open sheet', (tester) async {
    final state = _FakeAppState(deleteError: StateError('Internal details'));
    await _openEditor(tester, state, course: _legacyCourse);
    await _tap(tester, find.text('Delete class'));
    await _tap(tester, find.text('Delete'));

    expect(state.deletedId, _legacyCourse.id);
    _expectError('Could not delete class. Please try again.');
    expect(find.textContaining('Internal details'), findsNothing);
  });

  testWidgets('shows the missing class day error above the sheet', (
    tester,
  ) async {
    final state = _FakeAppState();
    await _openEditor(tester, state);
    await _tap(tester, find.text('Save class'));

    _expectError('Choose at least one class day.');
    expect(state.saved, isNull);
  });

  for (final (start, end, error) in [
    ('05:59', '07:00', 'Class start time must be 6:00 AM or later.'),
    ('09:00', '08:59', 'End time must be later than start time.'),
    ('09:00', '09:00', 'End time must be later than start time.'),
    ('06:00', '06:24', 'A class must be at least 25 minutes long.'),
    ('06:00', '06:25', null),
    ('06:00', '16:00', null),
    ('06:00', '16:01', 'A class cannot be longer than 10 hours.'),
  ]) {
    testWidgets('validates new class time $start–$end', (tester) async {
      final state = _FakeAppState();
      await _openEditor(tester, state);
      await _tap(tester, find.text('M'));
      await _setTime(tester, 'Start time', start);
      await _setTime(tester, 'End time', end);
      await _tap(tester, find.text('Save class'));

      if (error != null) {
        _expectError(error);
        expect(state.saved, isNull);
      } else {
        expect(state.saved?.startTime, '$start:00');
        expect(state.saved?.endTime, '$end:00');
        expect(find.byType(ClassEditorSheet), findsNothing);
      }
    });
  }

  testWidgets('a new class can save with the default times', (tester) async {
    final state = _FakeAppState();
    await _openEditor(tester, state);
    await _tap(tester, find.text('M'));
    await _tap(tester, find.text('Save class'));

    expect(state.saved?.startTime, '09:00:00');
    expect(state.saved?.endTime, '10:00:00');
  });

  testWidgets('editing validates changed times and allows restored times', (
    tester,
  ) async {
    final state = _FakeAppState();
    await _openEditor(tester, state, course: _legacyCourse);
    await _setTime(tester, 'End time', '07:01');
    await _tap(tester, find.text('Save class'));
    _expectError('Class start time must be 6:00 AM or later.');
    expect(state.saved, isNull);

    await _tap(tester, find.text('OK'));
    await _setTime(tester, 'End time', '07:00');
    await tester.enterText(find.byType(TextFormField), 'Updated class name');
    await _tap(tester, find.text('Save class'));

    expect(state.saved?.courseName, 'Updated class name');
    expect(state.saved?.startTime, '05:59:00');
    expect(state.saved?.endTime, '07:00:00');
  });
}
