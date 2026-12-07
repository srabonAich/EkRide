package com.ekride.users.validation;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;

public class BangladeshPhoneValidator implements ConstraintValidator<BangladeshPhone, String> {
    @Override
    public boolean isValid(String value, ConstraintValidatorContext context) {
        return PhoneNumberUtils.isValidOptionalBangladeshPhone(value);
    }
}
