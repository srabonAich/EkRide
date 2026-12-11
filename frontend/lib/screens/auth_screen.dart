import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/phone_validator.dart';
import 'package:ekride_frontend/core/theme.dart';
import 'package:ekride_frontend/core/university_email_validator.dart';
import 'package:ekride_frontend/screens/forgot_password_screen.dart';
import 'package:ekride_frontend/screens/otp_verification_screen.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  late final TabController _tabController;

  // Login Controllers (no prefilled dummy credentials)
  final _loginEmailController = TextEditingController();
  final _loginPassController = TextEditingController();
  bool _obscureLoginPass = true;

  // Register Controllers
  final _regNameController = TextEditingController();
  final _regEmailController = TextEditingController();
  final _regPassController = TextEditingController();
  final _regPhoneController = TextEditingController();
  final _regUnivController = TextEditingController();
  final _regStudentIdController = TextEditingController();
  bool _obscureRegPass = true;
  String _selectedRole = 'PASSENGER';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        context.read<AuthProvider>().clearError();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginEmailController.dispose();
    _loginPassController.dispose();
    _regNameController.dispose();
    _regEmailController.dispose();
    _regPassController.dispose();
    _regPhoneController.dispose();
    _regUnivController.dispose();
    _regStudentIdController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin(AuthProvider auth) async {
    if (auth.isLoading) return;
    final email = _loginEmailController.text.trim();
    final password = _loginPassController.text;

    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      auth.setValidationError('Please enter a valid email address.');
      return;
    }
    if (password.isEmpty) {
      auth.setValidationError('Please enter your password.');
      return;
    }

    await auth.login(email, password);
  }

  Future<void> _submitRegister(AuthProvider auth) async {
    if (auth.isLoading) return;
    final fullName = _regNameController.text.trim();
    final email = _regEmailController.text.trim();
    final password = _regPassController.text;
    final phone = _regPhoneController.text.trim();
    final university = _regUnivController.text.trim();
    final studentId = _regStudentIdController.text.trim();

    if (fullName.length < 2) {
      auth.setValidationError('Full name must be at least 2 characters.');
      return;
    }
    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      auth.setValidationError('Please enter a valid email address.');
      return;
    }
    final duEmailError = UniversityEmailValidator.validateForSignUp(email);
    if (duEmailError != null) {
      auth.setValidationError(duEmailError);
      return;
    }
    if (password.length < 6) {
      auth.setValidationError('Password must be at least 6 characters.');
      return;
    }
    final phoneError = PhoneValidator.validateOptionalBangladeshPhone(phone);
    if (phoneError != null) {
      auth.setValidationError(phoneError);
      return;
    }

    await auth.register(
      email: email,
      password: password,
      fullName: fullName,
      phone: phone.isEmpty ? null : phone,
      university: university.isEmpty ? null : university,
      studentId: studentId.isEmpty ? null : studentId,
      role: _selectedRole,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.pendingVerificationEmail != null) {
      return OtpVerificationScreen(
        email: auth.pendingVerificationEmail!,
        initialCooldownSeconds: auth.pendingInitialCooldownSeconds,
      );
    }
    if (auth.isForgotPasswordOpen) {
      return ForgotPasswordScreen(initialEmail: auth.forgotPasswordInitialEmail);
    }
    if (auth.prefilledLoginEmail != null) {
      _loginEmailController.text = auth.consumePrefilledLoginEmail()!;
      _loginPassController.clear();
      if (_tabController.index != 0) {
        _tabController.index = 0;
      }
    }

    final appSettings = context.watch<AppSettingsProvider>();

    final isDark = appSettings.isDarkMode;
    final isBn = appSettings.isBangla;

    final bg = AppTheme.getBackground(isDark);
    final surface = AppTheme.getSurface(isDark);
    final border = AppTheme.getBorder(isDark);
    final textPrimary = AppTheme.getTextPrimary(isDark);
    final textSecondary = AppTheme.getTextSecondary(isDark);

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 470),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: border, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.08),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Action Row: Language + Theme Switcher
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    InkWell(
                      onTap: () => appSettings.toggleLanguage(),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppTheme.getSurfaceLight(isDark),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: border),
                        ),
                        child: Text(
                          isBn ? '🇧🇩 বাংলা' : '🇬🇧 English',
                          style: TextStyle(
                            color: textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: isDark ? appSettings.tr('theme_light') : appSettings.tr('theme_dark'),
                      icon: Icon(
                        isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                        color: isDark ? AppTheme.accent : AppTheme.violet,
                        size: 20,
                      ),
                      onPressed: () => appSettings.toggleTheme(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // App Logo and Branding
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: AppTheme.primaryGradient,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primary.withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.directions_car_filled_rounded, color: Colors.black, size: 30),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'EkRide',
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          appSettings.tr('app_subtitle'),
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Tab Bar
                IgnorePointer(
                  ignoring: auth.isLoading,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppTheme.getSurfaceLight(isDark),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicatorColor: AppTheme.primary,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicatorWeight: 3,
                      labelColor: AppTheme.primary,
                      unselectedLabelColor: textSecondary,
                      labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      onTap: (_) {
                        auth.clearError();
                        setState(() {});
                      },
                      tabs: [
                        Tab(text: appSettings.tr('sign_in')),
                        Tab(text: appSettings.tr('register_account')),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                if (auth.errorMessage != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.danger.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.danger.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.error_outline, color: AppTheme.danger, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                auth.errorMessage!,
                                style: const TextStyle(color: AppTheme.danger, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        if (auth.requiresEmailVerification &&
                            auth.unverifiedLoginEmail != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: auth.isLoading
                                  ? null
                                  : () => auth.openVerificationForEmail(
                                        auth.unverifiedLoginEmail!,
                                      ),
                              icon: const Icon(
                                Icons.mark_email_read_outlined,
                                size: 16,
                                color: AppTheme.primary,
                              ),
                              label: const Text(
                                'Verify Email',
                                style: TextStyle(
                                  color: AppTheme.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                if (auth.infoMessage != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppTheme.primary, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            auth.infoMessage!,
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (_tabController.index == 0)
                  _buildLoginView(auth, appSettings, isDark)
                else
                  _buildRegisterView(auth, appSettings, isDark, textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginView(AuthProvider auth, AppSettingsProvider appSettings, bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTextField(
          _loginEmailController,
          appSettings.tr('email_hint'),
          Icons.email_outlined,
          isDark,
          enabled: !auth.isLoading,
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) => _submitLogin(auth),
        ),
        const SizedBox(height: 14),
        _buildTextField(
          _loginPassController,
          appSettings.tr('password_hint'),
          Icons.lock_outline,
          isDark,
          enabled: !auth.isLoading,
          isObscure: _obscureLoginPass,
          onToggleObscure: () => setState(() => _obscureLoginPass = !_obscureLoginPass),
          onSubmitted: (_) => _submitLogin(auth),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: auth.isLoading
                ? null
                : () => auth.openForgotPassword(_loginEmailController.text.trim()),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              appSettings.tr('forgot_password_link'),
              style: const TextStyle(
                color: AppTheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: auth.isLoading ? null : () => _submitLogin(auth),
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
                : Text(
                    appSettings.tr('sign_in_btn'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterView(
    AuthProvider auth,
    AppSettingsProvider appSettings,
    bool isDark,
    Color textSecondary,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTextField(
          _regNameController,
          appSettings.tr('fullname_hint'),
          Icons.person_outline,
          isDark,
          enabled: !auth.isLoading,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          _regEmailController,
          appSettings.tr('campus_email_hint'),
          Icons.email_outlined,
          isDark,
          enabled: !auth.isLoading,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 5),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              'Official Dhaka university email (e.g., @du.ac.bd, @g.bracu.ac.bd, @northsouth.edu)',
              style: TextStyle(
                color: AppTheme.getTextMuted(isDark),
                fontSize: 11,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildTextField(
          _regPassController,
          appSettings.tr('password_hint'),
          Icons.lock_outline,
          isDark,
          enabled: !auth.isLoading,
          isObscure: _obscureRegPass,
          onToggleObscure: () => setState(() => _obscureRegPass = !_obscureRegPass),
        ),
        const SizedBox(height: 12),
        _buildTextField(
          _regPhoneController,
          appSettings.tr('phone_hint'),
          Icons.phone_outlined,
          isDark,
          enabled: !auth.isLoading,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          _regUnivController,
          appSettings.tr('university_hint'),
          Icons.school_outlined,
          isDark,
          enabled: !auth.isLoading,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          _regStudentIdController,
          appSettings.tr('student_id_hint'),
          Icons.badge_outlined,
          isDark,
          enabled: !auth.isLoading,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildRoleChip(
                label: appSettings.tr('role_passenger'),
                value: 'PASSENGER',
                icon: Icons.person_outline,
                isDark: isDark,
                textSecondary: textSecondary,
                enabled: !auth.isLoading,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildRoleChip(
                label: appSettings.tr('role_driver'),
                value: 'DRIVER',
                icon: Icons.directions_car_outlined,
                isDark: isDark,
                textSecondary: textSecondary,
                enabled: !auth.isLoading,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: auth.isLoading ? null : () => _submitRegister(auth),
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
                : Text(
                    appSettings.tr('create_account_btn'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoleChip({
    required String label,
    required String value,
    required IconData icon,
    required bool isDark,
    required Color textSecondary,
    required bool enabled,
  }) {
    final isSelected = _selectedRole == value;
    return InkWell(
      onTap: enabled ? () => setState(() => _selectedRole = value) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primary.withValues(alpha: 0.16)
              : AppTheme.getSurfaceLight(isDark),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.primary : AppTheme.getBorder(isDark),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? AppTheme.primary : textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppTheme.primary : textSecondary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String hint,
    IconData icon,
    bool isDark, {
    bool isObscure = false,
    bool enabled = true,
    TextInputType? keyboardType,
    VoidCallback? onToggleObscure,
    ValueChanged<String>? onSubmitted,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.getSurfaceLight(isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.getBorder(isDark)),
      ),
      child: TextField(
        controller: controller,
        enabled: enabled,
        obscureText: isObscure,
        keyboardType: keyboardType,
        onSubmitted: onSubmitted,
        style: TextStyle(color: AppTheme.getTextPrimary(isDark), fontSize: 13.5),
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: AppTheme.getTextSecondary(isDark), size: 20),
          suffixIcon: onToggleObscure != null
              ? IconButton(
                  icon: Icon(
                    isObscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    color: AppTheme.getTextSecondary(isDark),
                    size: 18,
                  ),
                  onPressed: onToggleObscure,
                )
              : null,
          hintText: hint,
          hintStyle: TextStyle(color: AppTheme.getTextMuted(isDark), fontSize: 13),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }
}
