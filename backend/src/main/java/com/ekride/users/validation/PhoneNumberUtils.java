package com.ekride.users.validation;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Shared validation and normalization for Bangladesh mobile numbers.
 * Accepts 11-digit local (01[3-9]XXXXXXXX) and international (+8801[3-9]XXXXXXXX / 8801[3-9]XXXXXXXX)
 * formats and normalizes valid numbers to +8801XXXXXXXXX.
 */
public final class PhoneNumberUtils {
    public static final String INVALID_BD_PHONE_MESSAGE =
            "Please enter a valid 11-digit Bangladesh mobile number (e.g. 017XXXXXXXX or +88017XXXXXXXX)";

    private static final Pattern BD_PHONE_PATTERN = Pattern.compile("^(?:\\+?88)?(01[3-9]\\d{8})$");

    private PhoneNumberUtils() {}

    public static boolean isValidOptionalBangladeshPhone(String rawPhone) {
        if (rawPhone == null || rawPhone.trim().isEmpty()) {
            return true;
        }
        String compact = stripFormatting(rawPhone);
        return BD_PHONE_PATTERN.matcher(compact).matches();
    }

    public static String normalizeAndValidateBangladeshPhone(String rawPhone) {
        if (rawPhone == null) {
            return null;
        }
        String trimmed = rawPhone.trim();
        if (trimmed.isEmpty()) {
            return null;
        }
        String compact = stripFormatting(trimmed);
        Matcher matcher = BD_PHONE_PATTERN.matcher(compact);
        if (!matcher.matches()) {
            throw new IllegalArgumentException(INVALID_BD_PHONE_MESSAGE);
        }
        return "+88" + matcher.group(1);
    }

    private static String stripFormatting(String raw) {
        return raw.trim().replaceAll("[\\s-]+", "");
    }
}
