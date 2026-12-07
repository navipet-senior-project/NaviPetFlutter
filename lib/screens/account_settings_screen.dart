import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widget_previews.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/avatar_draft_controller.dart';
import '../data/profile_gateway.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/sticker.dart';
import 'avatar_crop_screen.dart';

const _navy = NaviColors.ink;
const _page = NaviColors.shallows;
const _divider = Divider(height: 2, thickness: 2, color: NaviColors.ink);

String _roleLabel(String? role) => switch (role) {
  'student' => 'Student',
  'professor' => 'Professor',
  _ => 'Role not set',
};

class AccountSettingsScreen extends StatelessWidget {
  const AccountSettingsScreen({super.key, this.pickImage});

  final Future<XFile?> Function()? pickImage;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final user = appState.activeUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Khoi Do';
    final email = user?.email.isNotEmpty == true
        ? user!.email
        : 'khoi.do@student.csulb.edu';
    return Scaffold(
      backgroundColor: _page,
      appBar: _appBar(context, 'Profile & Settings'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          StickerCard(
            radius: 28,
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    _AccountAvatar(name: name, pickImage: pickImage),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: NaviText.display(24, height: 1.1)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: Sticker.box(
                              color: NaviColors.gold,
                              radius: 16,
                              depth: 0,
                            ),
                            child: Text(
                              _roleLabel(user?.role),
                              style: NaviText.display(14),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            email,
                            style: NaviText.body(13, color: NaviColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => context.push('/account/edit'),
                    style: _outlineStyle(),
                    child: const Text('Edit Profile'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SettingsCard(
            title: 'ACCOUNT',
            items: [
              _SettingsItem(
                Icons.person_outline,
                'Your Profile',
                () => context.push('/account/edit'),
              ),
              _SettingsItem(
                Icons.manage_accounts_outlined,
                'Manage Account',
                () => context.push('/account/manage'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            title: 'SETTINGS',
            items: [
              _SettingsItem(
                Icons.accessible_forward,
                'Navigation & Accessibility',
                () => context.push('/account/accessibility'),
              ),
              _SettingsItem(
                Icons.volume_up_outlined,
                'Voice and Haptics',
                () => _prototypeNotice(context),
              ),
              _SettingsItem(
                Icons.notifications_none,
                'Notifications',
                () => _prototypeNotice(context),
              ),
              _SettingsItem(
                Icons.language,
                'Language',
                () => _prototypeNotice(context),
                trailing: 'English',
              ),
              _SettingsItem(
                Icons.cloud_download_outlined,
                'Offline Campus Map',
                () => _prototypeNotice(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            title: 'PRIVACY & SUPPORT',
            items: [
              _SettingsItem(
                Icons.lock_outline,
                'Privacy & Permissions',
                () => context.push('/account/privacy'),
              ),
              _SettingsItem(
                Icons.help_outline,
                'Help & Feedback',
                () => _prototypeNotice(context),
              ),
              _SettingsItem(
                Icons.info_outline,
                'About Navipet',
                () => _prototypeNotice(context),
              ),
            ],
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: appState.isBusy
                ? null
                : () => context.read<AppState>().signOut(),
            style: _outlineStyle(foreground: NaviColors.danger, fill: false),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.pickImage});

  /// Injected by widget tests; defaults to the photo library.
  final Future<XFile?> Function()? pickImage;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _name;
  String? _role;

  /// Null when the avatar cannot be edited (guest session or no backend).
  AvatarDraftController? _avatar;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    final current = appState.activeUser?.name;
    _name = TextEditingController(
      text: current?.isNotEmpty == true ? current : 'Khoi Do',
    );
    final savedRole = appState.activeUser?.role;
    _role = savedRole == 'student' || savedRole == 'professor'
        ? savedRole
        : null;
    final gateway = appState.profileGateway;
    if (gateway != null && appState.canEditAvatar) {
      _avatar = AvatarDraftController()..addListener(_onAvatarChanged);
    }
  }

  void _onAvatarChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    // The draft never reached the server; wiping the in-memory preview is
    // the whole cleanup.
    final previewBytes = _avatar?.pendingBytes;
    if (previewBytes != null) MemoryImage(previewBytes).evict();
    _avatar
      ?..removeListener(_onAvatarChanged)
      ..dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final avatar = _avatar;
    if (avatar == null || _saving) return;
    final bytes = await pickAndCropAvatar(context, pickImage: widget.pickImage);
    if (bytes == null || !mounted) return;
    final previous = avatar.pendingBytes;
    final error = avatar.pick(bytes);
    if (error != null) {
      _prototypeNotice(context, error);
      return;
    }
    if (previous != null) MemoryImage(previous).evict();
  }

  Future<void> _save() async {
    if (_role == null) {
      _prototypeNotice(context, 'Choose a role before saving your profile.');
      return;
    }
    final appState = context.read<AppState>();
    final avatar = _avatar;
    final user = appState.activeUser;
    if (avatar == null || user == null) {
      _prototypeNotice(
        context,
        'Profile changes saved locally for this prototype.',
      );
      context.pop();
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      _prototypeNotice(context, 'Display name cannot be blank.');
      return;
    }
    final nameChanged = name != user.name;
    final roleChanged = _role != user.role;
    final avatarBytes = avatar.pendingBytes;
    if (!nameChanged && !roleChanged && avatarBytes == null) {
      context.pop();
      return;
    }

    setState(() => _saving = true);
    try {
      await appState.saveProfile(
        displayName: nameChanged ? name : null,
        role: roleChanged ? _role : null,
        avatarBytes: avatarBytes,
      );
      if (!mounted) return;
      _prototypeNotice(context, 'Profile saved.');
      context.pop();
    } on ProfileApiException catch (error) {
      // The draft keeps the bytes, so Save can simply be tapped again.
      if (!mounted) return;
      _prototypeNotice(
        context,
        AvatarDraftController.messageFor(error) ??
            'Could not save your profile. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final email = appState.activeUser?.email ?? 'khoi.do@student.csulb.edu';
    final fetchedRole = appState.activeUser?.role;
    if (_role == null &&
        (fetchedRole == 'student' || fetchedRole == 'professor')) {
      _role = fetchedRole;
    }
    final avatar = _avatar;
    final previewBytes = avatar?.pendingBytes;
    return Scaffold(
      backgroundColor: _page,
      appBar: _appBar(context, 'Edit Profile'),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Save Changes'),
            style: _filledStyle(),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 4),
          Center(
            child: _EditableAvatar(
              editable: avatar != null,
              busy: _saving,
              onEdit: _saving ? null : _pickAvatar,
              avatar: _Avatar(
                name: _name.text,
                color: NaviColors.sharkBlue,
                radius: 48,
                imageBytes: previewBytes,
                imageUrl: appState.activeUser?.avatarUrl,
                onImageError: appState.reportAvatarLoadFailed,
              ),
            ),
          ),
          const SizedBox(height: 24),
          _label('Display Name'),
          TextField(
            controller: _name,
            inputFormatters: [LengthLimitingTextInputFormatter(80)],
            decoration: _fieldDecoration(Icons.badge_outlined),
          ),
          const SizedBox(height: 16),
          _label('CSULB Email'),
          TextFormField(
            enabled: false,
            initialValue: email,
            decoration: _fieldDecoration(Icons.mail_outline),
          ),
          // The address is never edited here: it changes only after a code
          // sent to the new address is confirmed.
          if (appState.canChangeEmail)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('change-email-entry'),
                onPressed: _saving
                    ? null
                    : () => context.push('/account/email'),
                child: const Text('Change email'),
              ),
            ),
          const SizedBox(height: 16),
          _label('Role *'),
          DropdownButtonFormField<String>(
            key: ValueKey('profile-role-$_role'),
            initialValue: _role,
            hint: const Text('Select a role'),
            decoration: _fieldDecoration(Icons.school_outlined),
            items: const [
              DropdownMenuItem(value: 'student', child: Text('Student')),
              DropdownMenuItem(value: 'professor', child: Text('Professor')),
            ],
            onChanged: (v) => setState(() => _role = v),
          ),
          const SizedBox(height: 28),
          const SharkTip(
            text:
                'Your profile information is private and used to personalize your campus navigation experience.',
          ),
        ],
      ),
    );
  }
}

class ManageAccountScreen extends StatelessWidget {
  const ManageAccountScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final user = appState.activeUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Khoi Do';
    final email = user?.email.isNotEmpty == true
        ? user!.email
        : 'khoi.do@student.csulb.edu';
    return Scaffold(
      backgroundColor: _page,
      appBar: _appBar(context, 'Manage Account'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _plainCard(
            Row(
              children: [
                _Avatar(
                  name: name,
                  color: user?.avatarColor,
                  radius: 30,
                  imageUrl: user?.avatarUrl,
                  onImageError: appState.reportAvatarLoadFailed,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: NaviText.display(20)),
                      Text(
                        email,
                        style: NaviText.body(14, color: NaviColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          _sectionTitle('ACCOUNT STATUS'),
          _plainCard(
            Column(
              children: [
                _KeyValue(
                  label: 'Campus Role',
                  value: _roleLabel(user?.role),
                  valueColor: NaviColors.swatchBlue,
                ),
                _divider,
                const _KeyValue(
                  label: 'Status',
                  value: 'Active',
                  valueColor: NaviColors.swatchSun,
                ),
                _divider,
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.verified_outlined,
                    color: NaviColors.kelp,
                  ),
                  title: Text('Connected with CSULB SSO'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          _sectionTitle('SETTINGS'),
          _plainCard(
            Column(
              children: [
                _ManageTile(
                  Icons.link,
                  'Manage connected campus account',
                  () => _prototypeNotice(context),
                ),
                _divider,
                _ManageTile(
                  Icons.download_outlined,
                  'Export Navipet data',
                  () => _prototypeNotice(context),
                ),
                _divider,
                _ManageTile(
                  Icons.logout,
                  'Sign Out',
                  appState.isBusy
                      ? null
                      : () => context.read<AppState>().signOut(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 46),
          Text(
            '⚠ DANGER ZONE',
            style: NaviText.display(15, color: NaviColors.danger),
          ),
          const SizedBox(height: 10),
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.all(16),
            decoration: Sticker.box(
              color: NaviColors.swatchCoral,
              radius: 22,
              depth: 4,
            ),
            child: Column(
              children: [
                Text(
                  'Deleting your account will permanently remove all associated Navipet data, including saved routes and preferences. This action requires secondary confirmation.',
                  style: NaviText.body(
                    14,
                    weight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _showDeleteDialog(context),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete Navipet Account'),
                    style: _outlineStyle(foreground: NaviColors.danger),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AccessibilityScreen extends StatefulWidget {
  const AccessibilityScreen({super.key});
  @override
  State<AccessibilityScreen> createState() => _AccessibilityScreenState();
}

class _AccessibilityScreenState extends State<AccessibilityScreen> {
  final Map<String, bool> values = {};
  Widget group(String title, List<(String, String?)> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _sectionTitle(title),
      Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: Sticker.box(radius: 22, depth: 4),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              SwitchListTile(
                value: values[rows[i].$1] ?? false,
                onChanged: (v) => setState(() => values[rows[i].$1] = v),
                activeThumbColor: NaviColors.ink,
                activeTrackColor: NaviColors.gold,
                inactiveThumbColor: NaviColors.ink,
                inactiveTrackColor: NaviColors.white,
                trackOutlineColor: const WidgetStatePropertyAll(NaviColors.ink),
                title: Text(rows[i].$1, style: NaviText.body(16)),
                subtitle: rows[i].$2 == null
                    ? null
                    : Text(
                        rows[i].$2!,
                        style: NaviText.body(
                          13,
                          weight: FontWeight.w600,
                          color: NaviColors.muted,
                        ),
                      ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 2,
                ),
              ),
              if (i != rows.length - 1) _divider,
            ],
          ],
        ),
      ),
      const SizedBox(height: 32),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _page,
    appBar: _appBar(context, 'Accessibility'),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        group('GUIDANCE', const [
          ('Voice guidance', 'Spoken turn-by-turn directions'),
          ('Haptic turn alerts', null),
        ]),
        group('VISUALS', const [
          ('High-contrast map', null),
          ('Larger map labels', null),
          ('Reduce motion', null),
          ('Screen-reader optimized directions', null),
        ]),
        FilledButton.icon(
          onPressed: () => _prototypeNotice(context),
          icon: const Icon(Icons.report_gmailerrorred),
          label: const Text('Report an accessibility issue'),
          style: _filledStyle(),
        ),
        const SizedBox(height: 12),
      ],
    ),
  );
}

class PrivacyPermissionsScreen extends StatefulWidget {
  const PrivacyPermissionsScreen({super.key});
  @override
  State<PrivacyPermissionsScreen> createState() =>
      _PrivacyPermissionsScreenState();
}

class _PrivacyPermissionsScreenState extends State<PrivacyPermissionsScreen> {
  bool precise = true;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _page,
    appBar: _appBar(context, 'Privacy & Permissions'),
    bottomNavigationBar: const SafeArea(
      child: Padding(
        padding: EdgeInsets.all(22),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.policy_outlined, size: 18, color: _navy),
            SizedBox(width: 6),
            Text('Privacy Policy', style: _policyStyle),
          ],
        ),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SharkTip(
          text:
              'Manage how NaviPet uses your data to provide campus navigation. We prioritize your privacy and only use data essential for your experience.',
        ),
        const SizedBox(height: 28),
        Text('App Permissions', style: NaviText.display(22)),
        const SizedBox(height: 14),
        Container(
          margin: const EdgeInsets.only(bottom: 4),
          decoration: Sticker.box(radius: 22, depth: 4),
          child: Column(
            children: [
              const _PermissionTile(
                Icons.location_on_outlined,
                'Location While Using',
                'Used for map guidance',
                'Always',
              ),
              _divider,
              SwitchListTile(
                value: precise,
                onChanged: (v) => setState(() => precise = v),
                activeThumbColor: NaviColors.ink,
                activeTrackColor: NaviColors.gold,
                inactiveThumbColor: NaviColors.ink,
                inactiveTrackColor: NaviColors.white,
                trackOutlineColor: const WidgetStatePropertyAll(NaviColors.ink),
                title: Text('Precise Location', style: NaviText.body(14)),
                subtitle: Text(
                  'Required for turn-by-turn',
                  style: NaviText.body(
                    13,
                    weight: FontWeight.w600,
                    color: NaviColors.muted,
                  ),
                ),
                secondary: const Icon(Icons.gps_fixed, color: _navy),
              ),
              _divider,
              const _PermissionTile(
                Icons.camera_alt_outlined,
                'Camera for Indoor AR',
                'Required to scan signs',
                'Enabled',
              ),
              _divider,
              const _PermissionTile(
                Icons.explore_outlined,
                'Motion and Orientation',
                null,
                'Enabled',
              ),
              _divider,
              const _PermissionTile(
                Icons.notifications_none,
                'Notifications',
                null,
                'On',
              ),
              _divider,
              const _PermissionTile(
                Icons.calendar_today_outlined,
                'Calendar Access',
                'Used to find class locations',
                'Disabled',
              ),
            ],
          ),
        ),
        const SizedBox(height: 38),
        Text('Activity History', style: NaviText.display(22)),
        const SizedBox(height: 14),
        _historyCard(
          context,
          Icons.history,
          'Recent Search History',
          "Manage or delete locations you've recently searched for on campus.",
          'Clear Recent Searches',
        ),
        const SizedBox(height: 16),
        _historyCard(
          context,
          Icons.route_outlined,
          'Navigation History',
          "Manage or delete records of routes you've navigated using NaviPet.",
          'Clear Navigation History',
        ),
      ],
    ),
  );
}

const _policyStyle = TextStyle(
  fontFamily: NaviFonts.body,
  fontSize: 13,
  fontWeight: FontWeight.w800,
  color: NaviColors.ink,
);

PreferredSizeWidget _appBar(BuildContext context, String title) => authAppBar(
  title: title,
  onBack: () => context.canPop() ? context.pop() : context.go('/map'),
);
ButtonStyle _outlineStyle({Color foreground = _navy, bool fill = true}) =>
    OutlinedButton.styleFrom(
      foregroundColor: foreground,
      backgroundColor: fill ? NaviColors.white : Colors.transparent,
      side: BorderSide(color: foreground, width: Sticker.border),
      minimumSize: const Size(44, 48),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      textStyle: NaviText.display(17),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    );
ButtonStyle _filledStyle() => FilledButton.styleFrom(
  backgroundColor: NaviColors.gold,
  foregroundColor: NaviColors.ink,
  disabledBackgroundColor: NaviColors.gold.withValues(alpha: .55),
  disabledForegroundColor: NaviColors.ink,
  minimumSize: const Size(44, 56),
  textStyle: NaviText.display(20),
  side: const BorderSide(color: NaviColors.ink, width: Sticker.border),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
);
Widget _label(String value) => Padding(
  padding: const EdgeInsets.only(left: 2, bottom: 6),
  child: Text(value, style: NaviText.display(16, weight: FontWeight.w600)),
);
InputDecoration _fieldDecoration(IconData icon) =>
    authInputDecoration(prefixIcon: icon);
Widget _sectionTitle(String value) => Padding(
  padding: const EdgeInsets.only(left: 4, bottom: 6),
  child: Text(
    value,
    style: NaviText.display(
      14,
      weight: FontWeight.w600,
      color: NaviColors.muted,
    ),
  ),
);
Widget _plainCard(Widget child) => StickerCard(
  radius: 22,
  depth: 4,
  padding: const EdgeInsets.all(16),
  child: child,
);

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.name,
    this.color,
    this.radius = 46,
    this.imageUrl,
    this.imageBytes,
    this.onImageError,
  });
  final String name;
  final Color? color;
  final double radius;
  final String? imageUrl;
  final Uint8List? imageBytes;
  final ValueChanged<String>? onImageError;
  @override
  Widget build(BuildContext context) => ProfileAvatar(
    name: name,
    color: color ?? NaviColors.sharkBlue,
    size: radius * 2,
    imageUrl: imageUrl,
    imageBytes: imageBytes,
    onImageError: onImageError,
    initialStyle: NaviText.display(radius * .8),
  );
}

/// An avatar with a progress overlay and, when [editable], a pencil badge.
class _EditableAvatar extends StatelessWidget {
  const _EditableAvatar({
    required this.avatar,
    required this.editable,
    this.busy = false,
    this.onEdit,
  });
  final Widget avatar;
  final bool editable;
  final bool busy;

  /// Null disables the badge (e.g. while saving).
  final VoidCallback? onEdit;
  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      avatar,
      if (busy)
        const Positioned.fill(
          child: Center(child: CircularProgressIndicator()),
        ),
      if (editable)
        Positioned(
          right: -4,
          bottom: -4,
          child: IconButton.filled(
            tooltip: 'Change profile photo',
            onPressed: busy ? null : onEdit,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              backgroundColor: NaviColors.gold,
              foregroundColor: NaviColors.ink,
              disabledBackgroundColor: NaviColors.white,
              disabledForegroundColor: NaviColors.muted,
              side: const BorderSide(color: NaviColors.ink, width: 2.5),
            ),
            icon: const Icon(Icons.edit, size: 18),
          ),
        ),
    ],
  );
}

/// The Profile & Settings avatar. There is no Save step on that screen, so a
/// cropped photo is saved straight away.
class _AccountAvatar extends StatefulWidget {
  const _AccountAvatar({required this.name, this.pickImage});

  final String name;
  final Future<XFile?> Function()? pickImage;
  @override
  State<_AccountAvatar> createState() => _AccountAvatarState();
}

class _AccountAvatarState extends State<_AccountAvatar> {
  bool _busy = false;

  Future<void> _change() async {
    final appState = context.read<AppState>();
    if (!appState.canEditAvatar || _busy) return;
    final bytes = await pickAndCropAvatar(context, pickImage: widget.pickImage);
    if (bytes == null || !mounted) return;
    if (bytes.length > AvatarDraftController.maxBytes) {
      _prototypeNotice(context, AvatarDraftController.tooLargeMessage);
      return;
    }
    setState(() => _busy = true);
    try {
      await appState.saveProfile(avatarBytes: bytes);
    } on ProfileApiException catch (error) {
      if (mounted) {
        _prototypeNotice(
          context,
          AvatarDraftController.messageFor(error) ??
              'Could not update your profile photo. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final user = appState.activeUser;
    return _EditableAvatar(
      editable: appState.canEditAvatar,
      busy: _busy,
      onEdit: _change,
      avatar: _Avatar(
        name: widget.name,
        color: user?.avatarColor,
        imageUrl: user?.avatarUrl,
        onImageError: appState.reportAvatarLoadFailed,
      ),
    );
  }
}

class _SettingsItem {
  const _SettingsItem(this.icon, this.label, this.onTap, {this.trailing});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.title, required this.items});
  final String title;
  final List<_SettingsItem> items;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _sectionTitle(title),
      Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: Sticker.box(radius: 22, depth: 4),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              ListTile(
                dense: true,
                minTileHeight: 48,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                leading: Icon(items[i].icon, color: _navy, size: 22),
                title: Text(items[i].label, style: NaviText.body(15)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (items[i].trailing != null)
                      Text(
                        items[i].trailing!,
                        style: NaviText.body(
                          14,
                          weight: FontWeight.w600,
                          color: NaviColors.muted,
                        ),
                      ),
                    const Icon(Icons.chevron_right, color: _navy),
                  ],
                ),
                onTap: items[i].onTap,
              ),
              if (i != items.length - 1) _divider,
            ],
          ],
        ),
      ),
    ],
  );
}

class _KeyValue extends StatelessWidget {
  const _KeyValue({
    required this.label,
    required this.value,
    required this.valueColor,
  });
  final String label, value;
  final Color valueColor;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(child: Text(label, style: NaviText.body(15))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: Sticker.box(color: valueColor, radius: 16, depth: 0),
          child: Text(value, style: NaviText.display(14)),
        ),
      ],
    ),
  );
}

class _ManageTile extends StatelessWidget {
  const _ManageTile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: _navy, size: 22),
    title: Text(label, style: NaviText.body(15)),
    trailing: const Icon(Icons.chevron_right, color: _navy),
    onTap: onTap,
  );
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile(this.icon, this.title, this.subtitle, this.value);
  final IconData icon;
  final String title, value;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: _navy),
    title: Text(title, style: NaviText.body(14)),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: NaviText.body(
              13,
              weight: FontWeight.w600,
              color: NaviColors.muted,
            ),
          ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: NaviText.body(14, weight: FontWeight.w600)),
        const Icon(Icons.chevron_right, size: 18, color: _navy),
      ],
    ),
  );
}

Widget _historyCard(
  BuildContext context,
  IconData icon,
  String title,
  String description,
  String button,
) => Container(
  margin: const EdgeInsets.only(bottom: 4),
  padding: const EdgeInsets.all(16),
  decoration: Sticker.box(radius: 22, depth: 4),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(icon, color: _navy),
          const SizedBox(width: 9),
          Text(title, style: NaviText.display(16)),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        description,
        style: NaviText.body(
          14,
          weight: FontWeight.w600,
          color: NaviColors.muted,
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () => _prototypeNotice(context, '$title cleared locally.'),
          style: _outlineStyle(),
          child: Text(button),
        ),
      ),
    ],
  ),
);
void _prototypeNotice(
  BuildContext context, [
  String message = 'This control is ready for backend integration.',
]) => ScaffoldMessenger.of(context).showSnackBar(
  SnackBar(
    content: Text(message, style: NaviText.body(14, color: NaviColors.white)),
    backgroundColor: NaviColors.ink,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  ),
);
void _showDeleteDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    backgroundColor: NaviColors.paper,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: NaviColors.ink, width: Sticker.border),
    ),
    title: Text('Delete Navipet Account?', style: NaviText.display(22)),
    content: Text(
      'This prototype does not delete any data. The backend team can connect account deletion here.',
      style: NaviText.body(15, weight: FontWeight.w600),
    ),
    actions: [
      TextButton(
        style: authLinkStyle(size: 15),
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: _filledStyle().copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        ),
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('Confirm UI'),
      ),
    ],
  ),
);

@Preview(group: 'Avatar', name: 'Pencil badge', size: Size(220, 220))
Widget editableAvatarPreview() => _avatarPreviewFrame(
  _EditableAvatar(
    avatar: const _Avatar(name: 'Jane Doe'),
    editable: true,
    onEdit: () {},
  ),
);

@Preview(group: 'Avatar', name: 'Uploading', size: Size(220, 220))
Widget uploadingAvatarPreview() => _avatarPreviewFrame(
  _EditableAvatar(
    avatar: const _Avatar(name: 'Jane Doe'),
    editable: true,
    busy: true,
    onEdit: () {},
  ),
);

@Preview(group: 'Avatar', name: 'Guest (no pencil)', size: Size(220, 220))
Widget guestAvatarPreview() => _avatarPreviewFrame(
  const _EditableAvatar(avatar: _Avatar(name: 'Guest'), editable: false),
);

Widget _avatarPreviewFrame(Widget child) => Material(
  color: _page,
  child: Center(child: child),
);
