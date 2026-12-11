package com.ekride.auth;

import com.ekride.common.GlobalExceptionHandler;
import com.ekride.config.AuthProperties;
import com.ekride.config.CorsConfig;
import com.ekride.security.JwtService;
import com.ekride.users.Role;
import com.ekride.users.User;
import com.ekride.users.UserRepository;
import com.ekride.users.UserService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.DisabledException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.filter.CorsFilter;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class ForgotAndResetPasswordTest {

    private Map<String, User> usersByEmail;
    private List<EmailOtp> otpStore;
    private AtomicLong userIdSeq;
    private AtomicLong otpIdSeq;
    private AtomicReference<String> lastSentOtp;
    private AtomicReference<OtpPurpose> lastSentPurpose;

    private PasswordEncoder passwordEncoder;
    private EmailService emailServiceSpy;
    private MockMvc mockMvc;
    private CorsConfigurationSource corsConfigurationSource;

    @BeforeEach
    void setUp() {
        usersByEmail = new ConcurrentHashMap<>();
        otpStore = new ArrayList<>();
        userIdSeq = new AtomicLong(1);
        otpIdSeq = new AtomicLong(1);
        lastSentOtp = new AtomicReference<>();
        lastSentPurpose = new AtomicReference<>();

        passwordEncoder = new BCryptPasswordEncoder();

        UserRepository userRepository = Mockito.mock(UserRepository.class);
        when(userRepository.findByEmail(any())).thenAnswer(inv ->
                Optional.ofNullable(usersByEmail.get(inv.<String>getArgument(0))));
        when(userRepository.existsByEmail(any())).thenAnswer(inv ->
                usersByEmail.containsKey(inv.<String>getArgument(0)));
        when(userRepository.existsByPhone(any())).thenReturn(false);
        when(userRepository.existsByPhoneAndIdNot(any(), any())).thenReturn(false);
        when(userRepository.save(any(User.class))).thenAnswer(inv -> {
            User u = inv.getArgument(0);
            if (u.getId() == null) {
                u.setId(userIdSeq.getAndIncrement());
            }
            usersByEmail.put(u.getEmail(), u);
            return u;
        });

        EmailOtpRepository emailOtpRepository = Mockito.mock(EmailOtpRepository.class);
        when(emailOtpRepository.save(any(EmailOtp.class))).thenAnswer(inv -> {
            EmailOtp otp = inv.getArgument(0);
            if (otp.getId() == null) {
                otp.setId(otpIdSeq.getAndIncrement());
                otpStore.add(otp);
            }
            return otp;
        });
        when(emailOtpRepository.saveAll(any())).thenAnswer(inv -> inv.getArgument(0));
        when(emailOtpRepository.findByEmailAndPurposeAndUsedAtIsNull(any(), any())).thenAnswer(inv -> {
            String email = inv.getArgument(0);
            OtpPurpose purpose = inv.getArgument(1);
            return otpStore.stream()
                    .filter(o -> email.equals(o.getEmail()) && purpose == o.getPurpose() && o.getUsedAt() == null)
                    .toList();
        });
        when(emailOtpRepository.findTopByEmailAndPurposeAndUsedAtIsNullOrderByCreatedAtDescIdDesc(any(), any()))
                .thenAnswer(inv -> {
                    String email = inv.getArgument(0);
                    OtpPurpose purpose = inv.getArgument(1);
                    return otpStore.stream()
                            .filter(o -> email.equals(o.getEmail())
                                    && purpose == o.getPurpose()
                                    && o.getUsedAt() == null)
                            .max(Comparator.comparing(EmailOtp::getCreatedAt).thenComparing(EmailOtp::getId));
                });
        when(emailOtpRepository.findTopByEmailAndPurposeOrderByCreatedAtDescIdDesc(any(), any()))
                .thenAnswer(inv -> {
                    String email = inv.getArgument(0);
                    OtpPurpose purpose = inv.getArgument(1);
                    return otpStore.stream()
                            .filter(o -> email.equals(o.getEmail()) && purpose == o.getPurpose())
                            .max(Comparator.comparing(EmailOtp::getCreatedAt).thenComparing(EmailOtp::getId));
                });

        AuthProperties authProperties = new AuthProperties();
        UniversityEmailValidator domainValidator = new UniversityEmailValidator(authProperties);

        emailServiceSpy = Mockito.spy(new EmailService(null, "", "", ""));
        doAnswer(inv -> {
            lastSentOtp.set(inv.getArgument(2));
            lastSentPurpose.set(inv.getArgument(3));
            return inv.callRealMethod();
        }).when(emailServiceSpy).sendOtpEmail(any(), any(), any(), any(), anyInt());

        OtpService otpService = new OtpService(emailOtpRepository, passwordEncoder, emailServiceSpy, authProperties);

        AuthenticationManager authManager = Mockito.mock(AuthenticationManager.class);
        when(authManager.authenticate(any(UsernamePasswordAuthenticationToken.class))).thenAnswer(inv -> {
            UsernamePasswordAuthenticationToken token = inv.getArgument(0);
            String email = token.getName();
            String rawPassword = String.valueOf(token.getCredentials());
            User user = usersByEmail.get(email);
            if (user == null || !passwordEncoder.matches(rawPassword, user.getPasswordHash())) {
                throw new BadCredentialsException("Invalid email or password");
            }
            if (!user.isActive()) {
                throw new DisabledException("Account is disabled");
            }
            return token;
        });

        UserService userService = new UserService(userRepository, null);
        JwtService jwtService = new JwtService(
                "404E635266556A586E3272357538782F413F4428472B4B6250645367566B5970", 86400000L);

        AuthController controller = new AuthController(
                authManager, userRepository, userService, passwordEncoder, jwtService, domainValidator, otpService);

        CorsConfig corsConfig = new CorsConfig();
        corsConfigurationSource = corsConfig.corsConfigurationSource();

        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .addFilters(new CorsFilter(corsConfigurationSource))
                .build();
    }

    private User seedUser(String email, String password, boolean active, boolean emailVerified) {
        User u = new User();
        u.setId(userIdSeq.getAndIncrement());
        u.setEmail(email);
        u.setPasswordHash(passwordEncoder.encode(password));
        u.setFullName("Test User");
        u.setRole(Role.PASSENGER);
        u.setActive(active);
        u.setEmailVerified(emailVerified);
        usersByEmail.put(email, u);
        return u;
    }

    @Test
    @DisplayName("Forgot Password returns generic 200 for existing/non-existing/disabled emails and supports non-DU accounts")
    void forgotPasswordAntiEnumerationAndDisabledHandling() throws Exception {
        seedUser("student1@univ.edu", "password123", true, true);
        seedUser("disabled@du.ac.bd", "password123", false, true);

        // Invalid email format rejected with 400
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "not-an-email" }
                                """))
                .andExpect(status().isBadRequest());

        String expectedMsg = "If an account exists for this email, a password reset code has been sent.";

        // Non-existing email -> generic 200, no OTP sent
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "nobody@du.ac.bd" }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.message").value(expectedMsg));
        assertTrue(otpStore.isEmpty());

        // Disabled account -> generic 200, no OTP sent
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "disabled@du.ac.bd" }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.message").value(expectedMsg));
        assertTrue(otpStore.isEmpty());

        // Existing non-DU seeded account -> generic 200 + PASSWORD_RESET OTP issued
        String resp = mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "student1@univ.edu" }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.message").value(expectedMsg))
                .andReturn().getResponse().getContentAsString();

        assertEquals(1, otpStore.size());
        assertEquals(OtpPurpose.PASSWORD_RESET, lastSentPurpose.get());
        assertFalse(resp.contains(lastSentOtp.get()));
    }

    @Test
    @DisplayName("Forgot Password enforces 60s cooldown (429) and re-issuing invalidates prior reset OTP")
    void forgotPasswordCooldown() throws Exception {
        seedUser("student@du.ac.bd", "password123", true, true);

        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "student@du.ac.bd" }
                                """))
                .andExpect(status().isOk());

        // Immediate repeat blocked with 429
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "student@du.ac.bd" }
                                """))
                .andExpect(status().isTooManyRequests());

        // After cooldown elapses -> succeeds and invalidates first OTP
        otpStore.get(0).setCreatedAt(Instant.now().minus(61, ChronoUnit.SECONDS));
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "student@du.ac.bd" }
                                """))
                .andExpect(status().isOk());

        assertNotNull(otpStore.get(0).getUsedAt());
        assertNull(otpStore.get(1).getUsedAt());
    }

    @Test
    @DisplayName("Wrong reset OTP increments attempts and locks after 5 failures; expired OTP and disabled user rejected")
    void resetOtpAttemptsExpiryAndDisabledUser() throws Exception {
        seedUser("reset@cs.du.ac.bd", "oldpass123", true, true);

        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "reset@cs.du.ac.bd" }
                                """))
                .andExpect(status().isOk());

        String validOtp = lastSentOtp.get();
        String wrongOtp = validOtp.equals("000000") ? "111111" : "000000";

        for (int attempt = 1; attempt <= 5; attempt++) {
            mockMvc.perform(post("/api/v1/auth/reset-password")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(String.format("""
                                    {
                                      "email": "reset@cs.du.ac.bd",
                                      "otp": "%s",
                                      "newPassword": "newpass123"
                                    }
                                    """, wrongOtp)))
                    .andExpect(status().isBadRequest());
            assertEquals(attempt, otpStore.get(0).getAttempts());
        }

        // Locked after 5 failures even with valid OTP
        assertNotNull(otpStore.get(0).getUsedAt());
        mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "reset@cs.du.ac.bd",
                                  "otp": "%s",
                                  "newPassword": "newpass123"
                                }
                                """, validOtp)))
                .andExpect(status().isBadRequest());

        // Issue a fresh OTP and expire it
        otpStore.get(0).setCreatedAt(Instant.now().minus(120, ChronoUnit.SECONDS));
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "reset@cs.du.ac.bd" }
                                """))
                .andExpect(status().isOk());
        String freshOtp = lastSentOtp.get();
        otpStore.get(1).setExpiresAt(Instant.now().minus(1, ChronoUnit.MINUTES));

        mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "reset@cs.du.ac.bd",
                                  "otp": "%s",
                                  "newPassword": "newpass123"
                                }
                                """, freshOtp)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Verification OTP has expired. Please request a new OTP."));

        // Disabled user blocked with 403 on reset-password
        seedUser("inactive@du.ac.bd", "oldpass123", false, true);
        mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "inactive@du.ac.bd",
                                  "otp": "123456",
                                  "newPassword": "newpass123"
                                }
                                """))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("OTP purposes are strictly isolated between SIGNUP_VERIFICATION and PASSWORD_RESET")
    void otpPurposeIsolation() throws Exception {
        // 1. Register -> receives SIGNUP_VERIFICATION OTP
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "iso@cs.du.ac.bd",
                                  "password": "password123",
                                  "fullName": "Isolation Tester",
                                  "phone": "01712345678"
                                }
                                """))
                .andExpect(status().isCreated());
        String signupOtp = lastSentOtp.get();

        // SIGNUP_VERIFICATION OTP must NOT work on /reset-password
        mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "iso@cs.du.ac.bd",
                                  "otp": "%s",
                                  "newPassword": "hacked123"
                                }
                                """, signupOtp)))
                .andExpect(status().isBadRequest());

        // 2. Request PASSWORD_RESET OTP
        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "iso@cs.du.ac.bd" }
                                """))
                .andExpect(status().isOk());
        String resetOtp = lastSentOtp.get();

        // PASSWORD_RESET OTP must NOT work on /verify-email (unless by coincidence equal to signupOtp)
        if (!resetOtp.equals(signupOtp)) {
            mockMvc.perform(post("/api/v1/auth/verify-email")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(String.format("""
                                    {
                                      "email": "iso@cs.du.ac.bd",
                                      "otp": "%s"
                                    }
                                    """, resetOtp)))
                    .andExpect(status().isBadRequest());
        }
    }

    @Test
    @DisplayName("Reset password updates hash, marks email verified, invalidates OTP reuse, and swaps login password")
    void successfulPasswordResetEndToEnd() throws Exception {
        // Start with an unverified user to also verify emailVerified becomes true on reset
        seedUser("unverified@du.ac.bd", "oldSecret123", true, false);

        mockMvc.perform(post("/api/v1/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "unverified@du.ac.bd" }
                                """))
                .andExpect(status().isOk());
        String resetOtp = lastSentOtp.get();

        // Short password rejected
        mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "unverified@du.ac.bd",
                                  "otp": "%s",
                                  "newPassword": "123"
                                }
                                """, resetOtp)))
                .andExpect(status().isBadRequest());

        // Valid reset succeeds without returning JWT or passwordHash
        String resetBody = mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "unverified@du.ac.bd",
                                  "otp": "%s",
                                  "newPassword": "newSecret456"
                                }
                                """, resetOtp)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data").doesNotExist())
                .andReturn().getResponse().getContentAsString();

        assertFalse(resetBody.contains("passwordHash"));
        assertFalse(resetBody.contains(resetOtp));
        assertTrue(usersByEmail.get("unverified@du.ac.bd").isEmailVerified());

        // Old password fails login (401)
        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "unverified@du.ac.bd", "password": "oldSecret123" }
                                """))
                .andExpect(status().isUnauthorized());

        // New password succeeds login (200)
        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "unverified@du.ac.bd", "password": "newSecret456" }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.emailVerified").value(true));

        // Reusing same OTP fails (400)
        mockMvc.perform(post("/api/v1/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "unverified@du.ac.bd",
                                  "otp": "%s",
                                  "newPassword": "anotherPass789"
                                }
                                """, resetOtp)))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("CORS allows http://localhost:3000 for forgot-password and reset-password")
    void corsAllowsLocalhost3000() throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", "/api/v1/auth/forgot-password");
        CorsConfiguration cors = corsConfigurationSource.getCorsConfiguration(request);
        assertNotNull(cors);
        assertNotNull(cors.checkOrigin("http://localhost:3000"));

        mockMvc.perform(options("/api/v1/auth/forgot-password")
                        .header("Origin", "http://localhost:3000")
                        .header("Access-Control-Request-Method", "POST")
                        .header("Access-Control-Request-Headers", "Content-Type"))
                .andExpect(status().isOk())
                .andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:3000"));

        mockMvc.perform(options("/api/v1/auth/reset-password")
                        .header("Origin", "http://localhost:3000")
                        .header("Access-Control-Request-Method", "POST")
                        .header("Access-Control-Request-Headers", "Content-Type"))
                .andExpect(status().isOk())
                .andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:3000"));
    }
}
