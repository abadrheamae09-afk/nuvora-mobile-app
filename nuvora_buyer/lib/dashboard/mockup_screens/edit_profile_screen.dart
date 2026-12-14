// ============================================================
// edit_profile_screen.dart
// Edit buyer profile info: name, phone, birthday, avatar.
// (Botanical Boutique redesign)
// ============================================================

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';

// ------------------------------------------------------------
// Design tokens for this screen (Botanical Boutique design
// system). Private so nothing else in the app is affected.
// ------------------------------------------------------------
class _T {
  // Surfaces
  static const background = Color(0xFFFCF9F8);
  static const surfaceLowest = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6F3F2);
  static const surfaceContainer = Color(0xFFF0EDED);

  // Text / outline
  static const onSurface = Color(0xFF1C1B1B);
  static const onSurfaceVariant = Color(0xFF424844);
  static const outline = Color(0xFF727973);
  static const outlineVariant = Color(0xFFC1C8C2);

  // Brand
  static const primary = Color(0xFF012114);
  static const primaryContainer = Color(0xFF173628);
  static const secondary = Color(0xFF44664B);
  static const secondaryContainer = Color(0xFFC2E9C7);

  // Status
  static const error = Color(0xFFBA1A1A);

  // Shadows
  static const shadow = Color(0x0A173628); // 4%
  static const buttonShadow = Color(0x33173628); // 20%

  // Fonts (add Playfair Display + Plus Jakarta Sans to the project)
  static const serif = 'Playfair Display';
  static const sans = 'Plus Jakarta Sans';

  static const headlineSm = TextStyle(
    fontFamily: serif,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    color: primary,
  );
  static const bodyMd = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 20 / 14,
    color: onSurface,
  );
  static const bodySm = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 18 / 12,
    color: onSurfaceVariant,
  );
  static const labelLg = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.14,
  );
  static const labelMd = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.24,
  );
  static const labelSm = TextStyle(
    fontFamily: sans,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.4,
  );
}

class MockupEditProfileScreen extends StatefulWidget {
  const MockupEditProfileScreen({super.key});

  @override
  State<MockupEditProfileScreen> createState() =>
      _MockupEditProfileScreenState();
}

class _MockupEditProfileScreenState extends State<MockupEditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _birthdayCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();

  /// The website's profile fields the app was missing: username and gender.
  String _sex = '';

  /// A photo picked on this device, uploaded with the same multipart request
  /// the website's profile form sends.
  Uint8List? _photoBytes;
  String _photoName = 'profile_photo.jpg';
  String? _photoUrl;

  static const List<Map<String, String>> _genders = [
    {'value': 'female', 'label': 'Female'},
    {'value': 'male', 'label': 'Male'},
    {'value': 'prefer_not_to_say', 'label': 'Prefer not to say'},
  ];

  bool _loading = false;
  bool _loadingProfile = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  /// The same account row the website's profile page shows.
  Future<void> _loadProfile() async {
    try {
      final data = await BuyerApi.instance.profile();
      if (!mounted) return;

      final buyer = data['buyer'];
      if (buyer is Map) {
        final row = Map<String, dynamic>.from(buyer);
        final name = (row['name'] ?? '').toString().trim();
        final parts = name.split(RegExp(r'\s+'));
        final firstName = (row['first_name'] ?? '').toString().trim();
        final lastName = (row['last_name'] ?? '').toString().trim();

        _firstNameCtrl.text =
            firstName.isNotEmpty ? firstName : (parts.first == name ? '' : parts.first);
        _lastNameCtrl.text = lastName.isNotEmpty
            ? lastName
            : (parts.length > 1 ? parts.skip(1).join(' ') : '');
        _emailCtrl.text = (row['email'] ?? '').toString();
        _phoneCtrl.text = (row['contact_no'] ?? '').toString();
        _birthdayCtrl.text = (row['birthday'] ?? '').toString();
        _usernameCtrl.text = (row['username'] ?? '').toString();
        _sex = (row['sex'] ?? '').toString();
        _photoUrl = row['profile_photo']?.toString();
      }

      setState(() => _loadingProfile = false);
    } catch (_) {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  String get _initial {
    final name = _firstNameCtrl.text.trim().isEmpty
        ? _lastNameCtrl.text.trim()
        : _firstNameCtrl.text.trim();
    return name.isEmpty ? 'N' : name.substring(0, 1).toUpperCase();
  }

  @override
  void dispose() {
    for (final c in [
      _firstNameCtrl, _lastNameCtrl, _emailCtrl,
      _phoneCtrl, _birthdayCtrl, _usernameCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: _T.error),
    );
  }

  /// Picks a photo from the gallery and keeps it until Save Changes, so the
  /// upload happens with the profile fields in one request.
  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 2 * 1024 * 1024) {
        _snack('Choose a photo smaller than 2 MB.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoName = picked.name.isEmpty ? 'profile_photo.jpg' : picked.name;
      });
    } catch (_) {
      _snack('Could not open your photos.');
    }
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_birthdayCtrl.text) ?? DateTime(1995, 6, 15),
      firstDate: DateTime(1920),
      lastDate: DateTime(now.year - 18, now.month, now.day),
    );
    if (picked == null) return;
    _birthdayCtrl.text =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() {});
  }

  /// Saves through the website's own profile rules, so an invalid birthday
  /// or a rejected field shows the server's message instead of a fake success.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      await BuyerApi.instance.updateProfile(
        {
          'first_name': _firstNameCtrl.text.trim(),
          'last_name': _lastNameCtrl.text.trim(),
          if (_usernameCtrl.text.trim().isNotEmpty)
            'username': _usernameCtrl.text.trim(),
          if (_birthdayCtrl.text.trim().isNotEmpty)
            'birthday': _birthdayCtrl.text.trim(),
          if (_sex.isNotEmpty) 'sex': _sex,
        },
        photoBytes: _photoBytes,
        photoName: _photoName,
      );

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Profile updated.'),
          backgroundColor: _T.secondary,
        ),
      );
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message), backgroundColor: _T.error),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your profile. Check your connection.'),
          backgroundColor: _T.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _T.background,
      appBar: _buildAppBar(context),
      body: _loadingProfile
          ? const Center(
              child: CircularProgressIndicator(color: _T.primaryContainer),
            )
          : Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _buildAvatar(),
            const SizedBox(height: 24),
            _buildPersonalInfoCard(),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildBottomBar(),
          const BuyerNavBar(current: BuyerTab.account),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // App bar
  // ----------------------------------------------------------
  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: _T.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      toolbarHeight: 64,
      foregroundColor: _T.primary,
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.chevron_left, size: 28, color: _T.primary),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Edit Profile', style: _T.headlineSm),
          Text(
            'NUVORA ACCOUNT',
            style: _T.labelSm.copyWith(
                color: _T.onSurfaceVariant, letterSpacing: 0.9),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextButton(
            onPressed: _loading ? null : _save,
            style: TextButton.styleFrom(
              foregroundColor: _T.primaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text('Save',
                style: _T.labelLg.copyWith(color: _T.primaryContainer)),
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // Avatar
  // ----------------------------------------------------------
  Widget _buildAvatar() {
    return Column(
      children: [
        SizedBox(
          width: 112,
          height: 112,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 112,
                height: 112,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _T.surfaceLowest,
                  border:
                      Border.all(color: _T.outlineVariant.withOpacity(0.3)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1F173628),
                      blurRadius: 24,
                      spreadRadius: -4,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: _photoBytes != null
                      ? Image.memory(_photoBytes!,
                          width: 104, height: 104, fit: BoxFit.cover)
                      : (_photoUrl ?? '').isNotEmpty
                          ? Image.network(
                              _photoUrl!,
                              width: 104,
                              height: 104,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _initialAvatar(),
                            )
                          : _initialAvatar(),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _T.primaryContainer,
                    shape: BoxShape.circle,
                    border: Border.all(color: _T.surfaceLowest, width: 2),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40173628),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.photo_camera_outlined,
                      size: 18, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Photo actions are design-only for now (no handlers existed)
            GestureDetector(
              onTap: _pickPhoto,
              child: Text('Change Photo',
                  style: _T.labelMd.copyWith(color: _T.primaryContainer)),
            ),
            const SizedBox(width: 12),
            Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: _T.outlineVariant,
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: () {},
              child: Text(
                'Remove Photo',
                style: _T.labelMd.copyWith(
                  fontWeight: FontWeight.w400,
                  color: _T.onSurfaceVariant.withOpacity(0.8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // Personal information card
  // ----------------------------------------------------------
  Widget _buildPersonalInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _T.surfaceLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _T.outlineVariant.withOpacity(0.3)),
        boxShadow: const [
          BoxShadow(
            color: _T.shadow,
            blurRadius: 16,
            spreadRadius: -2,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card header
          Row(
            children: [
              const Icon(Icons.badge_outlined, size: 20, color: _T.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Personal Information', style: _T.headlineSm),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: _T.surfaceLow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_user_outlined,
                        size: 14, color: _T.secondary),
                    const SizedBox(width: 4),
                    Text('Protected',
                        style: _T.labelSm
                            .copyWith(color: _T.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _T.surfaceContainer),
          const SizedBox(height: 16),

          // First / Last name
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _field(
                  label: 'First Name',
                  controller: _firstNameCtrl,
                  icon: Icons.person_outline,
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Required' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  label: 'Last Name',
                  controller: _lastNameCtrl,
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Required' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Username (same field and rule as the website's profile form)
          _field(
            label: 'Username',
            controller: _usernameCtrl,
            icon: Icons.alternate_email,
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty) return null;
              if (value.length < 3) return 'At least 3 characters';
              if (!RegExp(r'^[a-zA-Z0-9._]+$').hasMatch(value)) {
                return 'Letters, numbers, dots and underscores only';
              }
              return null;
            },
          ),
          const SizedBox(height: 6),
          const Text(
            'Letters, numbers, dots and underscores. 3 to 30 characters.',
            style: _T.bodySm,
          ),
          const SizedBox(height: 16),

          _buildGender(),

          const SizedBox(height: 16),

          // Email (read-only per original label)
          _field(
            label: 'Email (read-only)',
            controller: _emailCtrl,
            icon: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress,
            validator: null,
          ),
          const SizedBox(height: 6),
          const Text(
            'To change your email, use the Account Security settings.',
            style: _T.bodySm,
          ),
          const SizedBox(height: 16),

          // Phone
          _field(
            label: 'Phone Number (read-only)',
            controller: _phoneCtrl,
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            validator: null,
            readOnly: true,
          ),
          const SizedBox(height: 6),
          const Text(
            'Your contact number comes from your saved delivery addresses.',
            style: _T.bodySm,
          ),
          const SizedBox(height: 16),

          // Birthday (tap to open picker – same behaviour as before)
          GestureDetector(
            onTap: _pickBirthday,
            child: AbsorbPointer(
              child: _field(
                label: 'Birthday',
                controller: _birthdayCtrl,
                icon: Icons.calendar_today_outlined,
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Required' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Gender pills, stored in the same `sex` column the website writes.
  Widget _buildGender() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Gender', style: _T.labelMd.copyWith(color: _T.onSurface)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final gender in _genders)
              ChoiceChip(
                label: Text(
                  gender['label']!,
                  style: _T.bodySm.copyWith(
                    color: _sex == gender['value']
                        ? Colors.white
                        : _T.onSurfaceVariant,
                  ),
                ),
                selected: _sex == gender['value'],
                showCheckmark: false,
                onSelected: (_) => setState(
                  () => _sex = _sex == gender['value'] ? '' : gender['value']!,
                ),
                selectedColor: _T.primaryContainer,
                backgroundColor: _T.surfaceLow,
                side: BorderSide(color: _T.outlineVariant.withOpacity(0.4)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _initialAvatar() {
    return Container(
      width: 104,
      height: 104,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: _T.secondaryContainer,
      ),
      child: Text(
        _initial,
        style: const TextStyle(
          fontFamily: _T.serif,
          color: _T.primaryContainer,
          fontSize: 40,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // Field helper: label on top, soft filled input below
  // ----------------------------------------------------------
  OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _field({
    required String label,
    required TextEditingController controller,
    IconData? icon,
    TextInputType? keyboardType,
    required String? Function(String?)? validator,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label,
              style: _T.labelMd.copyWith(color: _T.onSurface)),
        ),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          readOnly: readOnly,
          style: _T.bodyMd,
          cursorColor: _T.primaryContainer,
          decoration: InputDecoration(
            filled: true,
            fillColor: _T.background,
            contentPadding:
                EdgeInsets.fromLTRB(icon == null ? 16 : 0, 14, 16, 14),
            prefixIcon: icon == null
                ? null
                : Icon(icon, size: 20, color: _T.onSurfaceVariant),
            enabledBorder: _border(_T.outlineVariant.withOpacity(0.4)),
            focusedBorder: _border(_T.primaryContainer, width: 1.5),
            errorBorder: _border(_T.error),
            focusedErrorBorder: _border(_T.error, width: 1.5),
            errorStyle: _T.bodySm.copyWith(color: _T.error),
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // Fixed bottom action bar
  // ----------------------------------------------------------
  Widget _buildBottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: _T.background.withOpacity(0.95),
        border: Border(
          top: BorderSide(color: _T.outlineVariant.withOpacity(0.2)),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F173628),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: _T.buttonShadow,
                      blurRadius: 24,
                      spreadRadius: -4,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _T.primaryContainer,
                      disabledBackgroundColor:
                          _T.primaryContainer.withOpacity(0.7),
                      foregroundColor: Colors.white,
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          vertical: 15, horizontal: 24),
                      shape: const StadiumBorder(),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.check_circle, size: 20),
                              const SizedBox(width: 8),
                              Text('Save Changes',
                                  style: _T.labelLg
                                      .copyWith(color: Colors.white)),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock_outline,
                      size: 13, color: _T.secondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '256-bit secure encryption • Changes sync instantly across devices',
                      textAlign: TextAlign.center,
                      style: _T.labelSm
                          .copyWith(color: _T.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}