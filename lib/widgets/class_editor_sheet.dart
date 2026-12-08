import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/course_class.dart';
import '../data/mapbox_config.dart';
import '../data/mapbox_navigation_service.dart';
import '../data/navigation_models.dart';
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
  late Set<int> _weekdays;
  late TimeOfDay _time;
  late TimeOfDay _endTime;
  late bool _isOnline;

  /// Saved or tapped color; null leaves an existing class uncolored.
  Color? _color;
  bool _saving = false;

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
    if (!_formKey.currentState!.validate()) return;
    if (_weekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose at least one class day.')),
      );
      return;
    }
    if (_toMinutes(_endTime) <= _toMinutes(_time)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }
    setState(() => _saving = true);
    final service = MapboxNavigationService(accessToken: mapboxPublicToken);
    try {
      // The Supabase class table keeps a coordinate for every row. Online
      // classes use a harmless campus fallback internally, but the app never
      // treats it as a location because isOnline remains true.
      var coordinate =
          widget.course?.coordinate ??
          const NavigationCoordinate(latitude: csulbLat, longitude: csulbLng);
      // Online classes have no campus location to geocode.
      if (!_isOnline) {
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
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save class: $error')));
      }
    } finally {
      service.dispose();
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
              if (!_isOnline)
                _field(
                  _building,
                  'Building or address',
                  'Vivian Engineering Center',
                ),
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
                    label: Text(_dayNames[index], style: NaviText.display(16)),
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
                    for (final (color, name) in _swatches) _swatch(color, name),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete class: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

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
  }) {
    return TextFormField(
      controller: controller,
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
