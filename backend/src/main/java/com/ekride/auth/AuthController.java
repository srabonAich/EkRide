package com.ekride.auth;

import com.ekride.auth.dto.AuthRequest;
import com.ekride.auth.dto.AuthResponse;
import com.ekride.auth.dto.ForgotPasswordRequest;
import com.ekride.auth.dto.RegisterRequest;
import com.ekride.auth.dto.ResendOtpRequest;
import com.ekride.auth.dto.ResetPasswordRequest;
import com.ekride.auth.dto.VerifyEmailRequest;
import com.ekride.common.ApiResponse;
import com.ekride.security.JwtService;
import com.ekride.users.Role;
import com.ekride.users.User;
import com.ekride.users.UserRepository;
import com.ekride.users.UserService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.DisabledException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.util.Locale;
import java.util.Optional;

@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {
    private final AuthenticationManager authenticationManager;
    private final UserRepository userRepository;
    private final UserService userService;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final UniversityEmailValidator universityEmailValidator;
    private final OtpService otpService;

    public AuthController(
            AuthenticationManager authenticationManager,
            UserRepository userRepository,
            UserService userService,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            UniversityEmailValidator universityEmailValidator,
            OtpService otpService) {
        this.authenticationManager = authenticationManager;
        this.userRepository = userRepository;
        this.userService = userService;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.universityEmailValidator = universityEmailValidator;
        this.otpService = otpService;
    }

    @PostMapping("/register")
    @Transactional
    public ResponseEntity<ApiResponse<AuthResponse>> register(@Valid @RequestBody RegisterRequest request) {
        String email = request.getEmail().trim().toLowerCase(Locale.ROOT);
        universityEmailValidator.validateForSignUp(email);

        String fullName = request.getFullName().trim();
        if (fullName.length() < 2) {
            throw new IllegalArgumentException("Full name must be at least 2 characters");
        }

        Role requestedRole = request.getRole() != null ? request.getRole() : Role.PASSENGER;
        if (requestedRole == Role.ADMIN) {
            throw new IllegalArgumentException("Cannot register with ADMIN role");
        }

        String phone = userService.normalizeAndValidatePhone(request.getPhone());
        String university = request.getUniversity() != null ? request.getUniversity() : request.getInstitution();

        Optional<User> existingOpt = userRepository.findByEmail(email);
        User user;
        if (existingOpt.isPresent()) {
            User existing = existingOpt.get();
            if (existing.isEmailVerified()) {
                throw new IllegalStateException("An account with this email already exists");
            }
            if (phone != null && userRepository.existsByPhoneAndIdNot(phone, existing.getId())) {
                throw new IllegalStateException("An account with this phone number already exists");
            }
            user = existing;
        } else {
            if (phone != null && userRepository.existsByPhone(phone)) {
                throw new IllegalStateException("An account with this phone number already exists");
            }
            user = new User();
            user.setEmail(email);
        }

        user.setPasswordHash(passwordEncoder.encode(request.getPassword()));
        user.setFullName(fullName);
        user.setPhone(phone);
        user.setUniversity(userService.normalizeOptionalText(university));
        user.setStudentId(userService.normalizeOptionalText(request.getStudentId()));
        user.setGender(userService.normalizeOptionalText(request.getGender()));
        user.setBio(userService.normalizeOptionalText(request.getBio()));
        user.setEmergencyContact(userService.normalizeOptionalText(request.getEmergencyContact()));
        user.setRole(requestedRole);
        user.setEmailVerified(false);
        user = userRepository.save(user);

        otpService.issueOtp(user.getEmail(), OtpPurpose.SIGNUP_VERIFICATION, user.getFullName());

        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(
                        "Registration successful. Please check your university email for the 6-digit verification OTP.",
                        AuthResponse.from(null, user)));
    }

    @PostMapping("/verify-email")
    public ResponseEntity<ApiResponse<AuthResponse>> verifyEmail(@Valid @RequestBody VerifyEmailRequest request) {
        String email = request.getEmail().trim().toLowerCase(Locale.ROOT);
        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new IllegalArgumentException("No account found for this email"));

        if (user.isEmailVerified()) {
            throw new IllegalStateException("Email is already verified. Please sign in.");
        }

        otpService.verifyOtp(email, OtpPurpose.SIGNUP_VERIFICATION, request.getOtp());

        user.setEmailVerified(true);
        user = userRepository.save(user);

        String token = jwtService.generateToken(user.getId(), user.getEmail(), user.getRole().name());
        return ResponseEntity.ok(ApiResponse.ok("Email verified successfully", AuthResponse.from(token, user)));
    }

    @PostMapping("/resend-otp")
    public ResponseEntity<ApiResponse<Void>> resendOtp(@Valid @RequestBody ResendOtpRequest request) {
        String email = request.getEmail().trim().toLowerCase(Locale.ROOT);
        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new IllegalArgumentException("No account found for this email"));

        if (user.isEmailVerified()) {
            throw new IllegalStateException("Email is already verified. Please sign in.");
        }

        otpService.enforceResendCooldown(email, OtpPurpose.SIGNUP_VERIFICATION);
        otpService.issueOtp(email, OtpPurpose.SIGNUP_VERIFICATION, user.getFullName());

        return ResponseEntity.ok(ApiResponse.ok(
                "A new verification OTP has been sent to your university email", null));
    }

    @PostMapping("/login")
    public ResponseEntity<ApiResponse<AuthResponse>> login(@Valid @RequestBody AuthRequest request) {
        String email = request.getEmail().trim().toLowerCase(Locale.ROOT);
        authenticationManager.authenticate(
                new UsernamePasswordAuthenticationToken(email, request.getPassword()));

        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new BadCredentialsException("Invalid email or password"));

        if (!user.isEmailVerified()) {
            throw new EmailNotVerifiedException("Please verify your university email before signing in");
        }

        String token = jwtService.generateToken(user.getId(), user.getEmail(), user.getRole().name());
        return ResponseEntity.ok(ApiResponse.ok("Login successful", AuthResponse.from(token, user)));
    }

    @PostMapping("/forgot-password")
    public ResponseEntity<ApiResponse<Void>> forgotPassword(@Valid @RequestBody ForgotPasswordRequest request) {
        String email = request.getEmail().trim().toLowerCase(Locale.ROOT);
        userRepository.findByEmail(email)
                .filter(User::isActive)
                .ifPresent(user -> {
                    otpService.enforceResendCooldown(email, OtpPurpose.PASSWORD_RESET);
                    otpService.issueOtp(email, OtpPurpose.PASSWORD_RESET, user.getFullName());
                });

        return ResponseEntity.ok(ApiResponse.ok(
                "If an account exists for this email, a password reset code has been sent.", null));
    }

    @PostMapping("/reset-password")
    public ResponseEntity<ApiResponse<Void>> resetPassword(@Valid @RequestBody ResetPasswordRequest request) {
        String email = request.getEmail().trim().toLowerCase(Locale.ROOT);
        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new IllegalArgumentException("Invalid reset code or email"));

        if (!user.isActive()) {
            throw new DisabledException("Account is disabled");
        }

        otpService.verifyOtp(email, OtpPurpose.PASSWORD_RESET, request.getOtp());

        user.setPasswordHash(passwordEncoder.encode(request.getNewPassword()));
        if (!user.isEmailVerified()) {
            user.setEmailVerified(true);
        }
        userRepository.save(user);

        return ResponseEntity.ok(ApiResponse.ok(
                "Password reset successfully. You can now sign in with your new password.", null));
    }
}
