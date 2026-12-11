import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/theme.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  final int initialCooldownSeconds;

  const OtpVerificationScreen({
    super.key,
    required this.email,
    this.initialCooldownSeconds = 0,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  static final RegExp _otpRegex = RegExp(r'^\d{6}$');
  static final RegExp _cooldownSecondsRegex = RegExp(r'(\d+)\s+seconds?');

  final _otpController = TextEditingController();
  Timer? _cooldownTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialCooldownSeconds > 0) {
      _startCooldown(widget.initialCooldownSeconds);
    }
  }

  @override
  void didUpdateWidget(covariant OtpVerificationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.email != widget.email) {
      _otpController.clear();
      _cooldownTimer?.cancel();
      _remainingSeconds = 0;
      if (widget.initialCooldownSeconds > 0) {
        _startCooldown(widget.initialCooldownSeconds);
      }
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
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

  Future<void> _submitVerify(AuthProvider auth) async {
    if (auth.isLoading) return;
    final otp = _otpController.text.trim();
    if (!_otpRegex.hasMatch(otp)) {
      auth.setValidationError('Please enter the 6-digit numeric verification code.');
      return;
    }
    await auth.verifyEmail(widget.email, otp);
  }

  Future<void> _handleResend(AuthProvider auth) async {
    if (auth.isLoading || _remainingSeconds > 0) return;
    final ok = await auth.resendOtp(widget.email);
    if (!mounted) return;
    if (ok) {
      _startCooldown(60);
    } else if (auth.lastErrorStatusCode == 429 && auth.errorMessage != null) {
      final match = _cooldownSecondsRegex.firstMatch(auth.errorMessage!);
      final parsed = match != null ? int.tryParse(match.group(1) ?? '') : null;
      _startCooldown(parsed ?? 60);
    }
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
                  child: const Icon(
                    Icons.mark_email_read_outlined,
                    color: Colors.black,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 18),

                Text(
                  'Verify University Email',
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
                  'Enter the 6-digit verification code sent to:',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    widget.email,
                    style: const TextStyle(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 22),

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
                    onSubmitted: (_) => _submitVerify(auth),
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
                const SizedBox(height: 8),
                Text(
                  'Code expires in 10 minutes • Check spam/junk if needed',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: auth.isLoading ? null : () => _submitVerify(auth),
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
                            'Verify Email',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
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
                          ? 'Resend OTP (${_remainingSeconds}s)'
                          : 'Resend OTP',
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
                const SizedBox(height: 14),

                TextButton.icon(
                  onPressed: auth.isLoading ? null : () => auth.clearPendingVerification(),
                  icon: Icon(Icons.arrow_back_rounded, size: 17, color: textSecondary),
                  label: Text(
                    'Back / Change Email',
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
}
