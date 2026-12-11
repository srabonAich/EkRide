package com.ekride.auth;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.MailException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Service;

/**
 * Hybrid email delivery service:
 * - SMTP mode when MAIL_USERNAME and MAIL_PASSWORD are configured.
 * - Dev fallback mode when SMTP credentials are missing/blank (logs OTP banner without crashing).
 */
@Service
public class EmailService {

    private static final Logger log = LoggerFactory.getLogger(EmailService.class);

    private final JavaMailSender mailSender;
    private final String mailUsername;
    private final String mailPassword;
    private final String mailFrom;

    @Autowired
    public EmailService(
            @Autowired(required = false) JavaMailSender mailSender,
            @Value("${spring.mail.username:}") String mailUsername,
            @Value("${spring.mail.password:}") String mailPassword,
            @Value("${ekride.mail.from:}") String mailFrom) {
        this.mailSender = mailSender;
        this.mailUsername = mailUsername;
        this.mailPassword = mailPassword;
        this.mailFrom = mailFrom;
    }

    public boolean isSmtpConfigured() {
        return mailSender != null && hasText(mailUsername) && hasText(mailPassword);
    }

    public void sendOtpEmail(
            String toEmail,
            String recipientName,
            String otp,
            OtpPurpose purpose,
            int expirationMinutes) {
        if (!isSmtpConfigured()) {
            log.info(
                    "\n============================================================\n"
                    + "[DEV EMAIL FALLBACK] SMTP credentials not configured.\n"
                    + "To:      {}\n"
                    + "Purpose: {}\n"
                    + "OTP:     {} (expires in {} minutes)\n"
                    + "============================================================",
                    toEmail, purpose, otp, expirationMinutes);
            return;
        }

        String fromAddress = hasText(mailFrom) ? mailFrom.trim() : mailUsername.trim();
        String greetingName = hasText(recipientName) ? recipientName.trim() : "Student";
        String subject = buildSubject(purpose);
        String body = buildBody(greetingName, otp, purpose, expirationMinutes);

        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(fromAddress);
        message.setTo(toEmail);
        message.setSubject(subject);
        message.setText(body);

        try {
            mailSender.send(message);
            log.info("Sent {} OTP email via SMTP to {}", purpose, toEmail);
        } catch (MailException ex) {
            log.error("Failed to send {} OTP email via SMTP to {}: {}", purpose, toEmail, ex.getMessage());
            throw new EmailDeliveryException("Unable to send verification email right now. Please try again later.", ex);
        }
    }

    private String buildSubject(OtpPurpose purpose) {
        return switch (purpose) {
            case SIGNUP_VERIFICATION -> "EkRide - Verify your university email";
            case PASSWORD_RESET -> "EkRide - Password reset verification code";
        };
    }

    private String buildBody(String greetingName, String otp, OtpPurpose purpose, int expirationMinutes) {
        String actionText = switch (purpose) {
            case SIGNUP_VERIFICATION -> "complete your EkRide university email verification";
            case PASSWORD_RESET -> "reset your EkRide account password";
        };
        return "Hi " + greetingName + ",\n\n"
                + "Your 6-digit EkRide verification code to " + actionText + " is:\n\n"
                + "    " + otp + "\n\n"
                + "This code will expire in " + expirationMinutes + " minutes.\n"
                + "If you did not request this code, you can safely ignore this email.\n\n"
                + "- EkRide Team";
    }

    private boolean hasText(String value) {
        return value != null && !value.trim().isEmpty();
    }
}
