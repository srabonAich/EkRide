import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/phone_validator.dart';
import 'package:ekride_frontend/core/theme.dart';
import 'package:ekride_frontend/models/user.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';
import 'package:ekride_frontend/services/avatar_picker.dart';
import 'package:ekride_frontend/widgets/user_avatar.dart';

class ProfileScreen extends StatefulWidget {
  final AvatarPicker? avatarPicker;

  const ProfileScreen({super.key, this.avatarPicker});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const List<String> _defaultGenderOptions = [
    '',
    'Male',
    'Female',
    'Non-binary',
    'Prefer not to say',
  ];

  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _universityController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _bioController = TextEditingController();
  final _emergencyContactController = TextEditingController();

  late final AvatarPicker _avatarPicker;
  String _selectedGender = '';
  bool _isEditing = false;
  bool _isRefreshing = false;
  bool _isPhotoBusy = false;
  bool _popScheduled = false;
  String? _localError;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _avatarPicker = widget.avatarPicker ?? AvatarPicker();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      auth.clearError();
      if (auth.currentUser != null) {
        _populateControllers(auth.currentUser!);
        _refreshFromBackend();
      }
    });
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _universityController.dispose();
    _studentIdController.dispose();
    _bioController.dispose();
    _emergencyContactController.dispose();
    super.dispose();
  }

  Future<void> _refreshFromBackend() async {
    if (!mounted) return;
    setState(() => _isRefreshing = true);
    final auth = context.read<AuthProvider>();
    final ok = await auth.refreshProfile();
    if (!mounted) return;
    setState(() => _isRefreshing = false);
    if (ok && !_isEditing && auth.currentUser != null) {
      _populateControllers(auth.currentUser!);
    }
  }

  void _populateControllers(User user) {
    _fullNameController.text = user.fullName;
    _phoneController.text = user.phone ?? '';
    _universityController.text = user.university ?? '';
    _studentIdController.text = user.studentId ?? '';
    _bioController.text = user.bio ?? '';
    _emergencyContactController.text = user.emergencyContact ?? '';
    _selectedGender = user.gender?.trim() ?? '';
  }

  void _enterEditMode(User user) {
    context.read<AuthProvider>().clearError();
    _populateControllers(user);
    setState(() {
      _isEditing = true;
      _localError = null;
      _successMessage = null;
    });
  }

  void _cancelEditMode(User user) {
    context.read<AuthProvider>().clearError();
    _populateControllers(user);
    setState(() {
      _isEditing = false;
      _localError = null;
    });
  }

  Future<void> _pickAndUploadPhoto(AuthProvider auth) async {
    if (_isPhotoBusy || auth.isLoading) return;
    auth.clearError();
    setState(() {
      _localError = null;
      _successMessage = null;
    });

    final picked = await _avatarPicker.pickImage();
    if (!mounted || picked == null) return;

    final validationError = AvatarFileValidator.validateImageBytes(picked.bytes);
    if (validationError != null) {
      setState(() => _localError = validationError);
      return;
    }

    setState(() => _isPhotoBusy = true);
    final ok = await auth.uploadProfilePhoto(
      bytes: picked.bytes,
      filename: picked.name.isNotEmpty ? picked.name : 'avatar.jpg',
    );
    if (!mounted) return;
    setState(() {
      _isPhotoBusy = false;
      if (ok) {
        _successMessage = 'Profile photo updated.';
      }
    });
  }

  Future<void> _removePhoto(AuthProvider auth) async {
    if (_isPhotoBusy || auth.isLoading) return;
    auth.clearError();
    setState(() {
      _isPhotoBusy = true;
      _localError = null;
      _successMessage = null;
    });

    final ok = await auth.deleteProfilePhoto();
    if (!mounted) return;
    setState(() {
      _isPhotoBusy = false;
      if (ok) {
        _successMessage = 'Profile photo removed.';
      }
    });
  }

  Future<void> _saveProfile(AuthProvider auth) async {
    if (auth.isLoading || _isPhotoBusy) return;
    auth.clearError();

    final fullName = _fullNameController.text.trim();
    final phone = _phoneController.text.trim();
    final university = _universityController.text.trim();
    final studentId = _studentIdController.text.trim();
    final bio = _bioController.text.trim();
    final emergencyContact = _emergencyContactController.text.trim();

    if (fullName.isEmpty) {
      setState(() => _localError = 'Full name is required.');
      return;
    }
    if (fullName.length < 2 || fullName.length > 100) {
      setState(() => _localError = 'Full name must be between 2 and 100 characters.');
      return;
    }
    final phoneError = PhoneValidator.validateOptionalBangladeshPhone(phone);
    if (phoneError != null) {
      setState(() => _localError = phoneError);
      return;
    }
    if (university.length > 255) {
      setState(() => _localError = 'University / Institution must not exceed 255 characters.');
      return;
    }
    if (studentId.length > 100) {
      setState(() => _localError = 'Student ID must not exceed 100 characters.');
      return;
    }
    if (bio.length > 500) {
      setState(() => _localError = 'Bio must not exceed 500 characters.');
      return;
    }
    if (emergencyContact.length > 100) {
      setState(() => _localError = 'Emergency contact must not exceed 100 characters.');
      return;
    }

    setState(() {
      _localError = null;
      _successMessage = null;
    });

    final ok = await auth.updateProfile(
      fullName: fullName,
      phone: phone,
      university: university,
      studentId: studentId,
      gender: _selectedGender,
      bio: bio,
      emergencyContact: emergencyContact,
    );

    if (!mounted) return;
    if (ok && auth.currentUser != null) {
      _populateControllers(auth.currentUser!);
      setState(() {
        _isEditing = false;
        _successMessage = 'Profile updated successfully.';
      });
    }
  }

  String _displayValue(String? value, {String fallback = 'Not set'}) {
    if (value == null || value.trim().isEmpty) return fallback;
    return value.trim();
  }

  String _formatMemberSince(DateTime? createdAt) {
    if (createdAt == null) return 'Not set';
    return DateFormat('MMM d, y').format(createdAt.toLocal());
  }

  List<String> _genderOptions() {
    if (_selectedGender.isNotEmpty && !_defaultGenderOptions.contains(_selectedGender)) {
      return [..._defaultGenderOptions, _selectedGender];
    }
    return _defaultGenderOptions;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final appSettings = context.watch<AppSettingsProvider>();
    final user = auth.currentUser;

    if (user == null) {
      if (!_popScheduled) {
        _popScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        });
      }
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

    final isDark = appSettings.isDarkMode;
    final bg = AppTheme.getBackground(isDark);
    final surface = AppTheme.getSurface(isDark);
    final surfaceLight = AppTheme.getSurfaceLight(isDark);
    final border = AppTheme.getBorder(isDark);
    final textPrimary = AppTheme.getTextPrimary(isDark);
    final textSecondary = AppTheme.getTextSecondary(isDark);
    final textMuted = AppTheme.getTextMuted(isDark);

    final isDriver = user.role == 'DRIVER';
    final hasPhoto = user.profilePhotoUrl != null && user.profilePhotoUrl!.trim().isNotEmpty;
    final errorToShow = _localError ?? auth.errorMessage;
    final isBusy = auth.isLoading || _isPhotoBusy;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        title: Text(
          _isEditing ? 'Edit Profile' : 'Student Profile',
          style: TextStyle(color: textPrimary, fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          if (!_isEditing)
            IconButton(
              tooltip: 'Refresh Profile',
              onPressed: _isRefreshing || isBusy ? null : _refreshFromBackend,
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                    )
                  : Icon(Icons.refresh_rounded, color: textSecondary),
            ),
          if (!_isEditing)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: isBusy ? null : () => _enterEditMode(user),
                icon: const Icon(Icons.edit_outlined, size: 17, color: AppTheme.primary),
                label: const Text(
                  'Edit Profile',
                  style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 540),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Avatar & Photo Controls
                Column(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        UserAvatar(
                          fullName: user.fullName,
                          profilePhotoUrl: user.profilePhotoUrl,
                          radius: 42,
                        ),
                        if (_isPhotoBusy)
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: isBusy ? null : () => _pickAndUploadPhoto(auth),
                          icon: const Icon(Icons.photo_camera_outlined, size: 16, color: AppTheme.primary),
                          label: Text(
                            hasPhoto ? 'Change Photo' : 'Upload Photo',
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.55)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                        if (hasPhoto)
                          OutlinedButton.icon(
                            onPressed: isBusy ? null : () => _removePhoto(auth),
                            icon: const Icon(Icons.delete_outline, size: 16, color: AppTheme.danger),
                            label: const Text(
                              'Remove Photo',
                              style: TextStyle(
                                color: AppTheme.danger,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppTheme.danger.withValues(alpha: 0.45)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'JPEG, PNG, or WebP • Max 2 MB',
                      style: TextStyle(color: textMuted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      user.fullName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _displayValue(user.university, fallback: 'Institution not set'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: (user.university != null && user.university!.trim().isNotEmpty)
                            ? AppTheme.secondary
                            : textMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        _badgeChip(
                          icon: Icons.star_rounded,
                          iconColor: Colors.amber,
                          label: '${user.rating.toStringAsFixed(2)} Peer Rating',
                          bgColor: AppTheme.accent.withValues(alpha: 0.15),
                          textColor: textPrimary,
                        ),
                        _badgeChip(
                          icon: isDriver ? Icons.directions_car_rounded : Icons.person_rounded,
                          iconColor: AppTheme.primary,
                          label: user.role,
                          bgColor: AppTheme.primary.withValues(alpha: 0.14),
                          textColor: AppTheme.primary,
                        ),
                        if (user.emailVerified)
                          _badgeChip(
                            icon: Icons.verified_outlined,
                            iconColor: AppTheme.primary,
                            label: 'Verified Email',
                            bgColor: AppTheme.primary.withValues(alpha: 0.12),
                            textColor: AppTheme.primary,
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                if (_successMessage != null)
                  _banner(
                    message: _successMessage!,
                    color: AppTheme.primary,
                    icon: Icons.check_circle_outline_rounded,
                  ),
                if (errorToShow != null)
                  _banner(
                    message: errorToShow,
                    color: AppTheme.danger,
                    icon: Icons.error_outline_rounded,
                  ),

                Divider(color: border),
                const SizedBox(height: 16),

                if (!_isEditing) ...[
                  _infoTile('Email Address', user.email, Icons.email_outlined, textPrimary, textMuted),
                  _infoTile('Phone', _displayValue(user.phone), Icons.phone_outlined, textPrimary, textMuted),
                  _infoTile(
                    'University / Institution',
                    _displayValue(user.university),
                    Icons.school_outlined,
                    textPrimary,
                    textMuted,
                  ),
                  _infoTile('Student ID', _displayValue(user.studentId), Icons.badge_outlined, textPrimary, textMuted),
                  _infoTile('Gender', _displayValue(user.gender), Icons.wc_outlined, textPrimary, textMuted),
                  _infoTile(
                    'Short Bio',
                    _displayValue(user.bio),
                    Icons.notes_rounded,
                    textPrimary,
                    textMuted,
                    multiline: true,
                  ),
                  _infoTile(
                    'Emergency Contact',
                    _displayValue(user.emergencyContact),
                    Icons.contact_phone_outlined,
                    textPrimary,
                    textMuted,
                  ),
                  _infoTile('Current Role', user.role, Icons.security_outlined, textPrimary, textMuted),
                  _infoTile(
                    'Member Since',
                    _formatMemberSince(user.createdAt),
                    Icons.calendar_today_outlined,
                    textPrimary,
                    textMuted,
                  ),
                  const SizedBox(height: 20),
                  if (user.role == 'PASSENGER' || user.role == 'DRIVER') ...[
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: isBusy
                            ? null
                            : () async {
                                setState(() => _successMessage = null);
                                await auth.switchRole(isDriver ? 'PASSENGER' : 'DRIVER');
                              },
                        icon: Icon(
                          isDriver ? Icons.person_outline : Icons.directions_car_outlined,
                          color: AppTheme.primary,
                        ),
                        label: Text(
                          isDriver ? 'Switch to Passenger Mode' : 'Switch to Driver Mode',
                          style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppTheme.primary),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: isBusy
                          ? null
                          : () {
                              auth.logout();
                              Navigator.of(context).popUntil((route) => route.isFirst);
                            },
                      icon: const Icon(Icons.logout_rounded, color: AppTheme.danger, size: 18),
                      label: const Text(
                        'Sign Out',
                        style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: AppTheme.danger.withValues(alpha: 0.5)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ] else ...[
                  Text(
                    'Editable Profile Details',
                    style: TextStyle(color: textPrimary, fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 14),
                  _buildEditField(
                    controller: _fullNameController,
                    label: 'Full Name *',
                    hint: 'Enter your full name',
                    icon: Icons.person_outline,
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    textMuted: textMuted,
                  ),
                  const SizedBox(height: 12),
                  _buildEditField(
                    controller: _phoneController,
                    label: 'Phone Number (Bangladesh 11-digit)',
                    hint: 'e.g. 01712345678 or +8801712345678',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    textMuted: textMuted,
                  ),
                  const SizedBox(height: 12),
                  _buildEditField(
                    controller: _universityController,
                    label: 'University / Institution',
                    hint: 'e.g. Dhaka University, BUET',
                    icon: Icons.school_outlined,
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    textMuted: textMuted,
                  ),
                  const SizedBox(height: 12),
                  _buildEditField(
                    controller: _studentIdController,
                    label: 'Student ID',
                    hint: 'e.g. DU-CSE-2021-042',
                    icon: Icons.badge_outlined,
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    textMuted: textMuted,
                  ),
                  const SizedBox(height: 12),
                  _buildGenderDropdown(
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    surface: surface,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  const SizedBox(height: 12),
                  _buildEditField(
                    controller: _bioController,
                    label: 'Short Bio',
                    hint: 'Tell peers a bit about your commute or department',
                    icon: Icons.notes_rounded,
                    maxLines: 3,
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    textMuted: textMuted,
                  ),
                  const SizedBox(height: 12),
                  _buildEditField(
                    controller: _emergencyContactController,
                    label: 'Emergency Contact',
                    hint: 'Name or phone number for emergencies',
                    icon: Icons.contact_phone_outlined,
                    enabled: !isBusy,
                    surfaceLight: surfaceLight,
                    border: border,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    textMuted: textMuted,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: surfaceLight.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Read-Only Account Details',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Email: ${user.email}  •  Rating: ${user.rating.toStringAsFixed(2)}  •  Member Since: ${_formatMemberSince(user.createdAt)}',
                          style: TextStyle(color: textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: isBusy ? null : () => _cancelEditMode(user),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: border),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(
                              'Cancel',
                              style: TextStyle(color: textSecondary, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: isBusy ? null : () => _saveProfile(auth),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: auth.isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                  )
                                : const Text(
                                    'Save Changes',
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badgeChip({
    required IconData icon,
    required Color iconColor,
    required String label,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 16),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _banner({
    required String message,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoTile(
    String label,
    String value,
    IconData icon,
    Color textPrimary,
    Color textMuted, {
    bool multiline = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Icon(icon, color: textMuted, size: 18),
          const SizedBox(width: 12),
          SizedBox(
            width: 155,
            child: Text(label, style: TextStyle(color: textMuted, fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: value == 'Not set' ? textMuted : textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required bool enabled,
    required Color surfaceLight,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required Color textMuted,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: surfaceLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            maxLines: maxLines,
            style: TextStyle(color: textPrimary, fontSize: 13.5),
            decoration: InputDecoration(
              prefixIcon: Icon(icon, color: textSecondary, size: 19),
              hintText: hint,
              hintStyle: TextStyle(color: textMuted, fontSize: 13),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderDropdown({
    required bool enabled,
    required Color surfaceLight,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Gender',
          style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: surfaceLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedGender,
              isExpanded: true,
              dropdownColor: surface,
              iconEnabledColor: textSecondary,
              style: TextStyle(color: textPrimary, fontSize: 13.5),
              onChanged: enabled
                  ? (val) {
                      if (val != null) {
                        setState(() => _selectedGender = val);
                      }
                    }
                  : null,
              items: _genderOptions()
                  .map(
                    (option) => DropdownMenuItem<String>(
                      value: option,
                      child: Row(
                        children: [
                          Icon(Icons.wc_outlined, color: textSecondary, size: 18),
                          const SizedBox(width: 12),
                          Text(option.isEmpty ? 'Not set' : option),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ],
    );
  }
}
