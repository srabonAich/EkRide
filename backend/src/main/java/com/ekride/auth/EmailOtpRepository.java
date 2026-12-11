package com.ekride.auth;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface EmailOtpRepository extends JpaRepository<EmailOtp, Long> {
    Optional<EmailOtp> findTopByEmailAndPurposeAndUsedAtIsNullOrderByCreatedAtDescIdDesc(
            String email, OtpPurpose purpose);

    Optional<EmailOtp> findTopByEmailAndPurposeOrderByCreatedAtDescIdDesc(
            String email, OtpPurpose purpose);

    List<EmailOtp> findByEmailAndPurposeAndUsedAtIsNull(String email, OtpPurpose purpose);
}
