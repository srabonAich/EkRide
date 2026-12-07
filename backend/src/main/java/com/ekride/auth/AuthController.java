package com.ekride.auth;

import com.ekride.auth.dto.AuthRequest;
import com.ekride.auth.dto.AuthResponse;
import com.ekride.auth.dto.RegisterRequest;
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
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {
    private final AuthenticationManager authenticationManager;
    private final UserRepository userRepository;
    private final UserService userService;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;

    public AuthController(
            AuthenticationManager authenticationManager,
            UserRepository userRepository,
            UserService userService,
            PasswordEncoder passwordEncoder,
            JwtService jwtService) {
        this.authenticationManager = authenticationManager;
        this.userRepository = userRepository;
        this.userService = userService;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
    }

    @PostMapping("/register")
    public ResponseEntity<ApiResponse<AuthResponse>> register(@Valid @RequestBody RegisterRequest request) {
        String email = request.getEmail().trim().toLowerCase();
        String fullName = request.getFullName().trim();
        if (fullName.length() < 2) {
            throw new IllegalArgumentException("Full name must be at least 2 characters");
        }

        Role requestedRole = request.getRole() != null ? request.getRole() : Role.PASSENGER;
        if (requestedRole == Role.ADMIN) {
            throw new IllegalArgumentException("Cannot register with ADMIN role");
        }

        String phone = userService.normalizeAndValidatePhone(request.getPhone());

        if (userRepository.existsByEmail(email)) {
            throw new IllegalStateException("An account with this email already exists");
        }
        if (phone != null && userRepository.existsByPhone(phone)) {
            throw new IllegalStateException("An account with this phone number already exists");
        }

        String university = request.getUniversity() != null ? request.getUniversity() : request.getInstitution();

        User user = new User();
        user.setEmail(email);
        user.setPasswordHash(passwordEncoder.encode(request.getPassword()));
        user.setFullName(fullName);
        user.setPhone(phone);
        user.setUniversity(userService.normalizeOptionalText(university));
        user.setStudentId(userService.normalizeOptionalText(request.getStudentId()));
        user.setGender(userService.normalizeOptionalText(request.getGender()));
        user.setBio(userService.normalizeOptionalText(request.getBio()));
        user.setEmergencyContact(userService.normalizeOptionalText(request.getEmergencyContact()));
        user.setRole(requestedRole);
        user = userRepository.save(user);

        String token = jwtService.generateToken(user.getId(), user.getEmail(), user.getRole().name());
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok("Registration successful", AuthResponse.from(token, user)));
    }

    @PostMapping("/login")
    public ResponseEntity<ApiResponse<AuthResponse>> login(@Valid @RequestBody AuthRequest request) {
        String email = request.getEmail().trim().toLowerCase();
        authenticationManager.authenticate(
                new UsernamePasswordAuthenticationToken(email, request.getPassword()));

        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new BadCredentialsException("Invalid email or password"));

        String token = jwtService.generateToken(user.getId(), user.getEmail(), user.getRole().name());
        return ResponseEntity.ok(ApiResponse.ok("Login successful", AuthResponse.from(token, user)));
    }
}
