import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/theme.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';

class ForgotPasswordScreen extends StatefulWidget {
  final String? initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _otpRegex = RegExp(r'^\d{6}$');
  static final RegExp _cooldownSecondsRegex = RegExp(r'(\d+)\s+seconds?');

  late final TextEditingController _emailController;
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  int _stage = 1;
  String _targetEmail = '';
  bool _obscureNewPass = true;
  bool _obscureConfirmPass = true;
  Timer? _cooldownTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    if (seconds <= 0) {
      if (mounted) {
        setState(() => _remainingSeconds = 0);
      }
      return;
    }
    setState(() => _remainingSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds -= 1);
      }
    });
  }

  Future<void> _submitSendCode(AuthProvider auth) async {
    if (auth.isLoading) return;
    final email = _emailController.text.trim();
    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      auth.setValidationError('Please enter a valid email address.');
      return;
    }

    final ok = await auth.requestPasswordReset(email);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _targetEmail = email.toLowerCase();
        _stage = 2;
      });
      _startCooldown(60);
    } else if (auth.lastErrorStatusCode == 429 && auth.errorMessage != null) {
      final parsed = _parseCooldownSeconds(auth.errorMessage!);
      _startCooldown(parsed);
    }
  }

  Future<void> _handleResend(AuthProvider auth) async {
    if (auth.isLoading || _remainingSeconds > 0) return;
    final ok = await auth.requestPasswordReset(_targetEmail);
    if (!mounted) return;
    if (ok) {
      _startCooldown(60);
    } else if (auth.lastErrorStatusCode == 429 && auth.errorMessage != null) {
      _startCooldown(_parseCooldownSeconds(auth.errorMessage!));
    }
  }

  int _parseCooldownSeconds(String message) {
    final match = _cooldownSecondsRegex.firstMatch(message);
    final parsed = match != null ? int.tryParse(match.group(1) ?? '') : null;
    return (parsed != null && parsed > 0) ? parsed : 60;
  }

  Future<void> _submitResetPassword(AuthProvider auth) async {
    if (auth.isLoading) return;
    final otp = _otpController.text.trim();
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (!_otpRegex.hasMatch(otp)) {
      auth.setValidationError('Please enter the 6-digit numeric reset code.');
      return;
    }
    if (newPassword.length < 6) {
      auth.setValidationError('New password must be at least 6 characters.');
      return;
    }
    if (newPassword != confirmPassword) {
      auth.setValidationError('New password and confirmation do not match.');
      return;
    }

    await auth.resetPassword(
      email: _targetEmail,
      otp: otp,
      newPassword: newPassword,
    );
  }

  void _goBackToStage1(AuthProvider auth) {
    auth.clearError();
    setState(() {
      _stage = 1;
      _emailController.text = _targetEmail;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final appSettings = context.watch<AppSettingsProvider>();

    final isDark = appSettings.isDarkMode;
    final isBn = appSettings.isBangla;

    final bg = AppTheme.getBackground(isDark);
    final surface = AppTheme.getSurface(isDark);
    final surfaceLight = AppTheme.getSurfaceLight(isDark);
    final border = AppTheme.getBorder(isDark);
    final textPrimary = AppTheme.getTextPrimary(isDark);
    final textSecondary = AppTheme.getTextSecondary(isDark);
    final textMuted = AppTheme.getTextMuted(isDark);

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    InkWell(
                      onTap: () => appSettings.toggleLanguage(),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: surfaceLight,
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

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: AppTheme.primaryGradient,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    _stage == 1 ? Icons.lock_reset_rounded : Icons.password_rounded,
                    color: Colors.black,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 18),

                Text(
                  _stage == 1
                      ? appSettings.tr('forgot_password_title')
                      : appSettings.tr('reset_password_title'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _stage == 1
                      ? appSettings.tr('forgot_password_subtitle')
                      : appSettings.tr('reset_password_subtitle'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textSecondary, fontSize: 13),
                ),
                if (_stage == 2) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          _targetEmail,
                          style: const TextStyle(
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: auth.isLoading ? null : () => _goBackToStage1(auth),
                        child: Text(
                          appSettings.tr('change_email'),
                          style: const TextStyle(
                            color: AppTheme.secondary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),

                if (auth.errorMessage != null)
                  Container(
                    padding: const EdgeInsets.all(11),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.danger.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.danger.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppTheme.danger, size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            auth.errorMessage!,
                            style: const TextStyle(color: AppTheme.danger, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (auth.infoMessage != null)
                  Container(
                    padding: const EdgeInsets.all(11),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppTheme.primary, size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            auth.infoMessage!,
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (_stage == 1) ...[
                  _buildInputField(
                    controller: _emailController,
                    hint: appSettings.tr('email_hint'),
                    icon: Icons.email_outlined,
                    isDark: isDark,
                    enabled: !auth.isLoading,
                    keyboardType: TextInputType.emailAddress,
                    onSubmitted: (_) => _submitSendCode(auth),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: auth.isLoading ? null : () => _submitSendCode(auth),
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
                              appSettings.tr('send_reset_code'),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                    ),
                  ),
                ] else ...[
                  Container(
                    decoration: BoxDecoration(
                      color: surfaceLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border),
                    ),
                    child: TextField(
                      controller: _otpController,
                      enabled: !auth.isLoading,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 8,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '000000',
                        hintStyle: TextStyle(
                          color: textMuted.withValues(alpha: 0.6),
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 8,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInputField(
                    controller: _newPasswordController,
                    hint: appSettings.tr('new_password_hint'),
                    icon: Icons.lock_outline,
                    isDark: isDark,
                    enabled: !auth.isLoading,
                    isObscure: _obscureNewPass,
                    onToggleObscure: () => setState(() => _obscureNewPass = !_obscureNewPass),
                  ),
                  const SizedBox(height: 12),
                  _buildInputField(
                    controller: _confirmPasswordController,
                    hint: appSettings.tr('confirm_password_hint'),
                    icon: Icons.lock_reset_outlined,
                    isDark: isDark,
                    enabled: !auth.isLoading,
                    isObscure: _obscureConfirmPass,
                    onToggleObscure: () =>
                        setState(() => _obscureConfirmPass = !_obscureConfirmPass),
                    onSubmitted: (_) => _submitResetPassword(auth),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: auth.isLoading ? null : () => _submitResetPassword(auth),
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
                              appSettings.tr('reset_password_btn'),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: (auth.isLoading || _remainingSeconds > 0)
                          ? null
                          : () => _handleResend(auth),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(
                        _remainingSeconds > 0
                            ? '${appSettings.tr('resend_code')} (${_remainingSeconds}s)'
                            : appSettings.tr('resend_code'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: BorderSide(
                          color: (auth.isLoading || _remainingSeconds > 0)
                              ? border
                              : AppTheme.primary.withValues(alpha: 0.7),
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextButton.icon(
                  onPressed: auth.isLoading ? null : () => auth.closeForgotPassword(),
                  icon: Icon(Icons.arrow_back_rounded, size: 17, color: textSecondary),
                  label: Text(
                    appSettings.tr('back_to_sign_in'),
                    style: TextStyle(
                      color: textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required bool isDark,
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
