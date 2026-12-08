import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/app_state.dart';
import '../data/campus_search_controller.dart';
import '../data/classes_gateway.dart';
import '../data/course_class.dart';
import '../data/mapbox_config.dart';
import '../data/mapbox_navigation_service.dart';
import '../data/navigation_flow_controller.dart';
import '../data/navigation_models.dart';
import '../data/search_location_provider.dart';
import '../theme/app_theme.dart';
import 'sticker.dart';

/// Opens the editor for [course], or for a new class when it is null.
void showClassEditorSheet(BuildContext context, [CourseClass? course]) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: NaviColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      side: BorderSide(color: NaviColors.ink, width: Sticker.border),
    ),
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<AppState>(),
      child: ClassEditorSheet(course: course),
    ),
  );
}

class ClassEditorSheet extends StatefulWidget {
  const ClassEditorSheet({super.key, this.course});

  final CourseClass? course;

  @override
  State<ClassEditorSheet> createState() => _ClassEditorSheetState();
}

class _ClassEditorSheetState extends State<ClassEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _name;
  late final TextEditingController _building;
  late final TextEditingController _room;
  final _buildingFocus = FocusNode();
  CampusSearchController? _buildingSearch;
  NavigationCoordinate? _buildingCoordinate;
  late Set<int> _weekdays;
  late TimeOfDay _time;
  late TimeOfDay _endTime;
  late final TimeOfDay _initialTime;
  late final TimeOfDay _initialEndTime;
  late bool _isOnline;

  /// Saved or tapped color; null leaves an existing class uncolored.
  Color? _color;
  bool _saving = false;

  /// Outlives the sheet, so a write that fails after dismissal is still shown.
  late NavigatorState _rootNavigator;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rootNavigator = Navigator.of(context, rootNavigator: true);
  }

  static const _dayNames = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _swatches = [
    (NaviColors.swatchBlue, 'Blue'),
    (NaviColors.swatchCoral, 'Coral'),
    (NaviColors.swatchMint, 'Mint'),
    (NaviColors.swatchSun, 'Sun'),
    (NaviColors.swatchLilac, 'Lilac'),
  ];

  @override
  void initState() {
    super.initState();
    final course = widget.course;
    _code = TextEditingController(text: course?.courseCode);
    _name = TextEditingController(text: course?.courseName);
    _building = TextEditingController(text: course?.building);
    _room = TextEditingController(text: course?.room);
    final gateway = context.read<NavigationFlowController?>()?.searchGateway;
    if (gateway != null) {
      _buildingSearch = CampusSearchController(
        gateway: gateway,
        location: const _ClassSearchLocation(),
      );
    }
    _weekdays = {...?course?.weekdays};
    final parts = course?.startTime.split(':');
    _time = parts == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    final endParts = course?.endTime.split(':');
    _endTime = endParts == null
        ? TimeOfDay(hour: (_time.hour + 1) % 24, minute: _time.minute)
        : TimeOfDay(
            hour: int.parse(endParts[0]),
            minute: int.parse(endParts[1]),
          );
    _initialTime = _time;
    _initialEndTime = _endTime;
    _isOnline = course?.isOnline ?? false;
    _color = course == null
        ? NaviColors.swatchBlue
        : context.read<AppState>().classColors[course.id];
    if (_isOnline) {
      _building.clear();
      _room.clear();
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _building.dispose();
    _room.dispose();
    _buildingFocus.dispose();
    _buildingSearch?.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  String _databaseTime(TimeOfDay value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    // Keep the value explicitly 24-hour and include seconds for PostgreSQL
    // time columns and stricter API validators.
    return '$hour:$minute:00';
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_weekdays.isEmpty) {
      await _showError('Choose at least one class day.');
      return;
    }
    if (widget.course == null ||
        _time != _initialTime ||
        _endTime != _initialEndTime) {
      final error = _timeError();
      if (error != null) {
        await _showError(error);
        return;
      }
    }
    setState(() => _saving = true);
    _buildingFocus.unfocus();
    MapboxNavigationService? service;
    try {
      // The Supabase class table keeps a coordinate for every row. Online
      // classes use a harmless campus fallback internally, but the app never
      // treats it as a location because isOnline remains true.
      var coordinate =
          _buildingCoordinate ??
          widget.course?.coordinate ??
          const NavigationCoordinate(latitude: csulbLat, longitude: csulbLng);
      // Online classes have no campus location to geocode.
      if (!_isOnline && _buildingCoordinate == null) {
        service = MapboxNavigationService(accessToken: mapboxPublicToken);
        // Geocoding improves the pin, but it must not prevent a class from
        // being saved when Mapbox is unavailable or does not recognize a
        // campus building name.
        try {
          final suggestions = await service
              .suggestPlaces(
                '${_building.text}, CSULB',
                proximity: const NavigationCoordinate(
                  latitude: csulbLat,
                  longitude: csulbLng,
                ),
              )
              .timeout(const Duration(seconds: 8));
          if (suggestions.isNotEmpty) {
            coordinate =
                (await service
                        .retrievePlace(suggestions.first)
                        .timeout(const Duration(seconds: 8)))
                    .coordinate;
          }
        } on TimeoutException {
          // Keep the campus fallback and continue saving.
        } on NavigationServiceException {
          // Keep the campus fallback and continue saving.
        }
      }
      if (!mounted) return;
      await context.read<AppState>().saveClass(
        CourseClassInput(
          id: widget.course?.id,
          courseCode: _isOnline && _code.text.trim().isEmpty
              ? _name.text
              : _code.text,
          courseName: _name.text,
          building: _isOnline ? 'Online' : _building.text,
          room: _room.text,
          weekdays: _weekdays.toList()..sort(),
          startTime: _databaseTime(_time),
          endTime: _databaseTime(_endTime),
          latitude: coordinate.latitude,
          longitude: coordinate.longitude,
          isOnline: _isOnline,
          color: _color,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      await _showError(
        _errorMessage(error, 'Could not save class. Please try again.'),
      );
    } finally {
      service?.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: AbsorbPointer(
          absorbing: _saving,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: NaviColors.ink,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  widget.course == null ? 'Add a class' : 'Edit class',
                  style: NaviText.display(26),
                ),
                const SizedBox(height: 16),
                if (!_isOnline)
                  Row(
                    children: [
                      Expanded(child: _field(_code, 'Course code', 'CS 328')),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _field(_room, 'Room', '518', required: false),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                _field(_name, 'Class name', 'Software Engineering'),
                const SizedBox(height: 12),
                if (!_isOnline) ...[
                  _field(
                    _building,
                    'Building or address',
                    'Vivian Engineering Center',
                    focusNode: _buildingFocus,
                    onChanged: (query) {
                      _buildingCoordinate = null;
                      _buildingSearch?.queryChanged(query);
                    },
                  ),
                  if (_buildingSearch case final search?)
                    _buildingSuggestions(search),
                ],
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Online class',
                    style: NaviText.body(16, weight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    _isOnline
                        ? 'No campus location needed'
                        : 'Use your location to check attendance',
                    style: NaviText.body(
                      13,
                      weight: FontWeight.w600,
                      color: NaviColors.muted,
                    ),
                  ),
                  value: _isOnline,
                  activeThumbColor: NaviColors.ink,
                  activeTrackColor: NaviColors.kelp,
                  onChanged: (value) => setState(() {
                    _isOnline = value;
                    if (value) {
                      _buildingCoordinate = null;
                      _buildingSearch?.reset();
                      _building.clear();
                      _room.clear();
                    }
                  }),
                ),
                const SizedBox(height: 16),
                Text(
                  'Meeting days',
                  style: NaviText.body(16, weight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  // 48px tap targets x7 only fit with no fixed gap; wraps at large text.
                  alignment: WrapAlignment.spaceBetween,
                  children: List.generate(7, (index) {
                    final day = index + 1;
                    return ChoiceChip(
                      label: Text(
                        _dayNames[index],
                        style: NaviText.display(16),
                      ),
                      selected: _weekdays.contains(day),
                      showCheckmark: false,
                      selectedColor: NaviColors.gold,
                      backgroundColor: NaviColors.white,
                      side: const BorderSide(color: NaviColors.ink, width: 2.5),
                      shape: const CircleBorder(),
                      // Tight chips so all seven days fit on one row.
                      labelPadding: EdgeInsets.zero,
                      padding: const EdgeInsets.all(10),
                      onSelected: (selected) => setState(() {
                        selected ? _weekdays.add(day) : _weekdays.remove(day);
                      }),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule, color: NaviColors.ink),
                  title: Text(
                    'Start time',
                    style: NaviText.body(16, weight: FontWeight.w800),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final value = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (value != null) setState(() => _time = value);
                    },
                    child: Text(
                      _time.format(context),
                      style: NaviText.display(17),
                    ),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule, color: NaviColors.ink),
                  title: Text(
                    'End time',
                    style: NaviText.body(16, weight: FontWeight.w800),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final value = await showTimePicker(
                        context: context,
                        initialTime: _endTime,
                      );
                      if (value != null) setState(() => _endTime = value);
                    },
                    child: Text(
                      _endTime.format(context),
                      style: NaviText.display(17),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Color',
                  style: NaviText.display(15, weight: FontWeight.w600),
                ),
                Padding(
                  // Room for the selection ring, which the scroll view would clip.
                  padding: const EdgeInsets.all(6),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (color, name) in _swatches)
                        _swatch(color, name),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (widget.course != null) ...[
                  StickerButton.secondary(
                    label: 'Delete class',
                    icon: Icons.delete_outline,
                    onPressed: _saving ? null : _delete,
                  ),
                  const SizedBox(height: 8),
                ],
                StickerButton(
                  label: _saving ? 'Saving class…' : 'Save class',
                  onPressed: _saving ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final course = widget.course;
    if (course == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: NaviColors.paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: NaviColors.ink, width: Sticker.border),
        ),
        title: const Text('Delete class?'),
        content: Text('Remove ${course.courseCode} from your schedule?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: NaviColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await context.read<AppState>().deleteClass(course.id);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      await _showError(
        _errorMessage(error, 'Could not delete class. Please try again.'),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _errorMessage(Object error, String fallback) => switch (error) {
    PostgrestException(code: '23514' || '23P01', :final message) => message,
    ClassesApiException(:final message) => message,
    _ => fallback,
  };

  Future<void> _showError(String message) => showDialog<void>(
    context: mounted ? context : _rootNavigator.context,
    builder: (context) => AlertDialog(
      backgroundColor: NaviColors.paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: NaviColors.ink, width: Sticker.border),
      ),
      scrollable: true,
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Widget _swatch(Color color, String name) {
    // Without a color, preselect what the calendar shows today.
    final selected =
        color ==
        (_color ?? (_isOnline ? NaviColors.swatchBlue : NaviColors.swatchSun));
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => setState(() => _color = color),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: NaviColors.ink, width: 3),
            boxShadow: selected
                ? const [
                    BoxShadow(color: NaviColors.ink, spreadRadius: 6),
                    BoxShadow(color: NaviColors.shallows, spreadRadius: 3),
                  ]
                : const [
                    BoxShadow(color: NaviColors.ink, offset: Offset(0, 3)),
                  ],
          ),
          child: selected
              ? const Icon(Icons.check, color: NaviColors.ink)
              : null,
        ),
      ),
    );
  }

  int _toMinutes(TimeOfDay value) => value.hour * 60 + value.minute;

  String? _timeError() {
    final start = _toMinutes(_time);
    final duration = _toMinutes(_endTime) - start;
    if (start < 6 * 60) return 'Class start time must be 6:00 AM or later.';
    if (duration <= 0) return 'End time must be later than start time.';
    if (duration < 25) return 'A class must be at least 25 minutes long.';
    if (duration > 10 * 60) return 'A class cannot be longer than 10 hours.';
    return null;
  }

  Widget _buildingSuggestions(CampusSearchController search) {
    return ListenableBuilder(
      listenable: Listenable.merge([search, _buildingFocus]),
      builder: (context, _) {
        if (!_buildingFocus.hasFocus || _saving) {
          return const SizedBox.shrink();
        }
        if (search.status
            case CampusSearchStatus.offline ||
                CampusSearchStatus.unauthorized ||
                CampusSearchStatus.apiError) {
          return const Text(
            'Building suggestions unavailable. Enter it manually.',
          );
        }
        return Column(
          children: [
            for (final place
                in search.results
                    .where(
                      (place) => place.type == CampusDestinationType.building,
                    )
                    .take(5))
              ListTile(
                title: Text(place.title),
                subtitle: place.buildingCode == null
                    ? null
                    : Text(place.buildingCode!),
                onTap: () {
                  _building.text = place.title;
                  _buildingCoordinate = place.outdoorDestination;
                  search.reset();
                  _buildingFocus.unfocus();
                },
              ),
          ],
        );
      },
    );
  }

  OutlineInputBorder _border(double width, [Color color = NaviColors.ink]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    bool required = true,
    FocusNode? focusNode,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      readOnly: _saving,
      validator: required ? _required : null,
      textCapitalization: TextCapitalization.words,
      style: NaviText.body(16),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: NaviColors.white,
        labelStyle: NaviText.body(14, color: NaviColors.muted),
        floatingLabelStyle: NaviText.body(14, weight: FontWeight.w800),
        border: _border(2.5),
        enabledBorder: _border(2.5),
        focusedBorder: _border(3.5),
        errorBorder: _border(2.5, NaviColors.danger),
        focusedErrorBorder: _border(3.5, NaviColors.danger),
      ),
    );
  }
}

class _ClassSearchLocation implements SearchLocationProvider {
  const _ClassSearchLocation();

  @override
  Future<SearchLocationResult> locationFor(String normalizedQuery) async =>
      const SearchLocationResult.notRequired();
}
