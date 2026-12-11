package com.ekride.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;

import java.util.ArrayList;
import java.util.List;

@Configuration
@ConfigurationProperties(prefix = "ekride.auth")
public class AuthProperties {
    private boolean includeBuiltInDhakaDomains = true;
    private List<String> allowedEmailDomains = new ArrayList<>();
    private int otpExpirationMinutes = 10;
    private int otpMaxAttempts = 5;
    private int otpResendCooldownSeconds = 60;

    public boolean isIncludeBuiltInDhakaDomains() {
        return includeBuiltInDhakaDomains;
    }

    public void setIncludeBuiltInDhakaDomains(boolean includeBuiltInDhakaDomains) {
        this.includeBuiltInDhakaDomains = includeBuiltInDhakaDomains;
    }

    public List<String> getAllowedEmailDomains() {
        return allowedEmailDomains;
    }

    public void setAllowedEmailDomains(List<String> allowedEmailDomains) {
        if (allowedEmailDomains == null) {
            this.allowedEmailDomains = new ArrayList<>();
            return;
        }
        List<String> normalized = new ArrayList<>();
        for (String entry : allowedEmailDomains) {
            if (entry == null) {
                continue;
            }
            for (String part : entry.split(",")) {
                String trimmed = part.trim().toLowerCase();
                while (trimmed.startsWith(".")) {
                    trimmed = trimmed.substring(1);
                }
                if (!trimmed.isEmpty()) {
                    normalized.add(trimmed);
                }
            }
        }
        this.allowedEmailDomains = normalized;
    }

    public int getOtpExpirationMinutes() {
        return otpExpirationMinutes;
    }

    public void setOtpExpirationMinutes(int otpExpirationMinutes) {
        this.otpExpirationMinutes = otpExpirationMinutes;
    }

    public int getOtpMaxAttempts() {
        return otpMaxAttempts;
    }

    public void setOtpMaxAttempts(int otpMaxAttempts) {
        this.otpMaxAttempts = otpMaxAttempts;
    }

    public int getOtpResendCooldownSeconds() {
        return otpResendCooldownSeconds;
    }

    public void setOtpResendCooldownSeconds(int otpResendCooldownSeconds) {
        this.otpResendCooldownSeconds = otpResendCooldownSeconds;
    }
}
