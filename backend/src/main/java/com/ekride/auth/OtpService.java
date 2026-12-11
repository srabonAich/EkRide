package com.ekride.auth;

import com.ekride.config.AuthProperties;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Locale;

@Service
public class OtpService {

    private static final SecureRandom SECURE_RANDOM = new SecureRandom();

    private final EmailOtpRepository emailOtpRepository;
    private final PasswordEncoder passwordEncoder;
    private final EmailService emailService;
    private final AuthProperties authProperties;

    public OtpService(
            EmailOtpRepository emailOtpRepository,
            PasswordEncoder passwordEncoder,
            EmailService emailService,
            AuthProperties authProperties) {
        this.emailOtpRepository = emailOtpRepository;
        this.passwordEncoder = passwordEncoder;
        this.emailService = emailService;
        this.authProperties = authProperties;
    }

    @Transactional
    public void issueOtp(String email, OtpPurpose purpose, String recipientName) {
        String normalizedEmail = normalizeEmail(email);
        Instant now = Instant.now();

        invalidateActiveOtps(normalizedEmail, purpose, now);

        String rawOtp = generateSixDigitOtp();
        EmailOtp otpEntity = new EmailOtp();
        otpEntity.setEmail(normalizedEmail);
        otpEntity.setOtpHash(passwordEncoder.encode(rawOtp));
        otpEntity.setPurpose(purpose);
        otpEntity.setCreatedAt(now);
        otpEntity.setExpiresAt(now.plus(authProperties.getOtpExpirationMinutes(), ChronoUnit.MINUTES));
        otpEntity.setAttempts(0);
        emailOtpRepository.save(otpEntity);

        emailService.sendOtpEmail(
                normalizedEmail,
                recipientName,
                rawOtp,
                purpose,
                authProperties.getOtpExpirationMinutes());
    }

    public void enforceResendCooldown(String email, OtpPurpose purpose) {
        String normalizedEmail = normalizeEmail(email);
        int cooldownSeconds = authProperties.getOtpResendCooldownSeconds();
        if (cooldownSeconds <= 0) {
            return;
        }

        emailOtpRepository.findTopByEmailAndPurposeOrderByCreatedAtDescIdDesc(normalizedEmail, purpose)
                .ifPresent(latest -> {
                    Instant allowedAt = latest.getCreatedAt().plusSeconds(cooldownSeconds);
                    Instant now = Instant.now();
                    if (allowedAt.isAfter(now)) {
                        long remainingSeconds = Math.max(1L, Duration.between(now, allowedAt).toSeconds() + 1);
                        throw new OtpRateLimitException(
                                "Please wait " + remainingSeconds + " seconds before requesting a new OTP");
                    }
                });
    }

    @Transactional(noRollbackFor = IllegalArgumentException.class)
    public void verifyOtp(String email, OtpPurpose purpose, String rawOtp) {
        String normalizedEmail = normalizeEmail(email);
        String candidateOtp = rawOtp != null ? rawOtp.trim() : "";

        EmailOtp activeOtp = emailOtpRepository
                .findTopByEmailAndPurposeAndUsedAtIsNullOrderByCreatedAtDescIdDesc(normalizedEmail, purpose)
                .orElseThrow(() -> new IllegalArgumentException(
                        "No active verification OTP found. Please request a new code."));

        int maxAttempts = authProperties.getOtpMaxAttempts();
        Instant now = Instant.now();

        if (activeOtp.getAttempts() >= maxAttempts) {
            activeOtp.setUsedAt(now);
            emailOtpRepository.save(activeOtp);
            throw new IllegalArgumentException(
                    "Too many failed verification attempts. Please request a new OTP.");
        }

        if (activeOtp.getExpiresAt().isBefore(now)) {
            throw new IllegalArgumentException(
                    "Verification OTP has expired. Please request a new OTP.");
        }

        if (!passwordEncoder.matches(candidateOtp, activeOtp.getOtpHash())) {
            int nextAttempts = activeOtp.getAttempts() + 1;
            activeOtp.setAttempts(nextAttempts);
            if (nextAttempts >= maxAttempts) {
                activeOtp.setUsedAt(now);
                emailOtpRepository.save(activeOtp);
                throw new IllegalArgumentException(
                        "Invalid verification OTP. Maximum attempts reached; please request a new OTP.");
            }
            emailOtpRepository.save(activeOtp);
            int remaining = maxAttempts - nextAttempts;
            throw new IllegalArgumentException(
                    "Invalid verification OTP. " + remaining + " attempt(s) remaining.");
        }

        activeOtp.setUsedAt(now);
        emailOtpRepository.save(activeOtp);
        invalidateActiveOtps(normalizedEmail, purpose, now);
    }

    private void invalidateActiveOtps(String normalizedEmail, OtpPurpose purpose, Instant now) {
        List<EmailOtp> activeOtps = emailOtpRepository.findByEmailAndPurposeAndUsedAtIsNull(normalizedEmail, purpose);
        if (!activeOtps.isEmpty()) {
            for (EmailOtp active : activeOtps) {
                active.setUsedAt(now);
            }
            emailOtpRepository.saveAll(activeOtps);
        }
    }

    private String generateSixDigitOtp() {
        return String.format("%06d", SECURE_RANDOM.nextInt(1_000_000));
    }

    private String normalizeEmail(String email) {
        return email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
    }
}
