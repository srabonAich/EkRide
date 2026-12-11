package com.ekride.auth;

import com.ekride.common.GlobalExceptionHandler;
import com.ekride.config.AuthProperties;
import com.ekride.security.JwtService;
import com.ekride.users.Role;
import com.ekride.users.User;
import com.ekride.users.UserRepository;
import com.ekride.users.UserService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.Mockito;
import org.springframework.http.MediaType;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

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
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class EmailVerificationAndOtpTest {

    private Map<String, User> usersByEmail;
    private List<EmailOtp> otpStore;
    private AtomicLong userIdSeq;
    private AtomicLong otpIdSeq;

    private UserRepository userRepository;
    private EmailOtpRepository emailOtpRepository;
    private PasswordEncoder passwordEncoder;
    private AuthProperties authProperties;
    private UniversityEmailValidator domainValidator;
    private AtomicReference<String> lastSentOtp;
    private EmailService emailServiceSpy;
    private OtpService otpService;
    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        usersByEmail = new ConcurrentHashMap<>();
        otpStore = new ArrayList<>();
        userIdSeq = new AtomicLong(1);
        otpIdSeq = new AtomicLong(1);
        lastSentOtp = new AtomicReference<>();

        userRepository = Mockito.mock(UserRepository.class);
        when(userRepository.findByEmail(any())).thenAnswer(inv ->
                Optional.ofNullable(usersByEmail.get(inv.<String>getArgument(0))));
        when(userRepository.existsByEmail(any())).thenAnswer(inv ->
                usersByEmail.containsKey(inv.<String>getArgument(0)));
        when(userRepository.existsByPhone(any())).thenAnswer(inv -> {
            String phone = inv.getArgument(0);
            return usersByEmail.values().stream().anyMatch(u -> phone.equals(u.getPhone()));
        });
        when(userRepository.existsByPhoneAndIdNot(any(), any())).thenAnswer(inv -> {
            String phone = inv.getArgument(0);
            Long id = inv.getArgument(1);
            return usersByEmail.values().stream()
                    .anyMatch(u -> phone.equals(u.getPhone()) && !id.equals(u.getId()));
        });
        when(userRepository.save(any(User.class))).thenAnswer(inv -> {
            User u = inv.getArgument(0);
            if (u.getId() == null) {
                u.setId(userIdSeq.getAndIncrement());
            }
            usersByEmail.put(u.getEmail(), u);
            return u;
        });

        emailOtpRepository = Mockito.mock(EmailOtpRepository.class);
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

        passwordEncoder = new BCryptPasswordEncoder();
        authProperties = new AuthProperties();
        domainValidator = new UniversityEmailValidator(authProperties);

        EmailService fallbackEmailService = new EmailService(null, "", "", "");
        emailServiceSpy = Mockito.spy(fallbackEmailService);
        doAnswer(inv -> {
            lastSentOtp.set(inv.getArgument(2));
            return inv.callRealMethod();
        }).when(emailServiceSpy).sendOtpEmail(any(), any(), any(), any(), anyInt());

        otpService = new OtpService(emailOtpRepository, passwordEncoder, emailServiceSpy, authProperties);

        AuthenticationManager authManager = Mockito.mock(AuthenticationManager.class);
        UserService userService = new UserService(userRepository, null);
        JwtService jwtService = new JwtService(
                "404E635266556A586E3272357538782F413F4428472B4B6250645367566B5970", 86400000L);

        AuthController controller = new AuthController(
                authManager, userRepository, userService, passwordEncoder, jwtService, domainValidator, otpService);

        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    @DisplayName("Dhaka university domain validator allows all 64+ Dhaka universities + subdomains and rejects spoofs")
    void domainValidation() {
        List<String> validEmails = List.of(
                "student@du.ac.bd",
                "srabon@cs.du.ac.bd",
                "srabon-2022115890@cs.du.ac.bd",
                "USER@EEE.DU.AC.BD",
                "lab@sub.dept.du.ac.bd",
                "std@ug.buet.ac.bd",
                "std@g.bracu.ac.bd",
                "std@northsouth.edu",
                "std@bscse.uiu.ac.bd",
                "std@diu.edu.bd",
                "std@daffodilvarsity.edu.bd",
                "std@uap-bd.edu",
                "std@student.bup.edu.bd",
                "std@student.aiub.edu",
                "std@std.ewubd.edu",
                "std@student.green.edu.bd",
                "std@student.mist.ac.bd",
                "std@presidency.edu.bd",
                "std@zums.edu.bd"
        );
        for (String valid : validEmails) {
            assertTrue(domainValidator.isAllowedUniversityEmail(valid), "Expected valid: " + valid);
        }

        List<String> invalidEmails = List.of(
                "user@fakedu.ac.bd",
                "user@du.ac.bd.evil.com",
                "user@buet.ac.bd.evil.com",
                "user@notnorthsouth.edu",
                "user@gmail.com",
                "student@univ.edu",
                "user@.du.ac.bd",
                "user@foo..du.ac.bd",
                "bad-email"
        );
        for (String invalid : invalidEmails) {
            assertFalse(domainValidator.isAllowedUniversityEmail(invalid), "Expected rejected: " + invalid);
        }

        // Leftover ALLOWED_EMAIL_DOMAINS=du.ac.bd must NOT shrink the built-in Dhaka university list
        AuthProperties leftoverDuOnly = new AuthProperties();
        leftoverDuOnly.setAllowedEmailDomains(List.of("du.ac.bd"));
        UniversityEmailValidator mergedValidator = new UniversityEmailValidator(leftoverDuOnly);
        assertTrue(mergedValidator.isAllowedUniversityEmail("std@g.bracu.ac.bd"));
        assertTrue(mergedValidator.isAllowedUniversityEmail("std@northsouth.edu"));
        assertTrue(mergedValidator.isAllowedUniversityEmail("std@du.ac.bd"));

        // Extra custom domain merges cleanly with built-in Dhaka domains
        AuthProperties extraDomain = new AuthProperties();
        extraDomain.setAllowedEmailDomains(List.of("customuniv.edu.bd, ruet.ac.bd"));
        UniversityEmailValidator extraValidator = new UniversityEmailValidator(extraDomain);
        assertTrue(extraValidator.isAllowedUniversityEmail("std@ruet.ac.bd"));
        assertTrue(extraValidator.isAllowedUniversityEmail("std@cse.customuniv.edu.bd"));
        assertTrue(extraValidator.isAllowedUniversityEmail("std@ug.buet.ac.bd"));
    }

    @Test
    @DisplayName("Sign Up rejects non-DU emails with 400 and omits JWT until OTP verification")
    void signUpRequiresDuEmailAndVerifyReturnsJwt() throws Exception {
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "attacker@du.ac.bd.evil.com",
                                  "password": "password123",
                                  "fullName": "Evil User",
                                  "phone": "01712345678"
                                }
                                """))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.success").value(false));

        String signupResponse = mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "srabon-2022115890@cs.du.ac.bd",
                                  "password": "password123",
                                  "fullName": "Srabon DU",
                                  "phone": "01712345678",
                                  "university": "University of Dhaka"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data.token").doesNotExist())
                .andExpect(jsonPath("$.data.emailVerified").value(false))
                .andReturn()
                .getResponse()
                .getContentAsString();

        String rawOtp = lastSentOtp.get();
        assertNotNull(rawOtp);
        assertTrue(rawOtp.matches("^\\d{6}$"));
        assertFalse(signupResponse.contains(rawOtp));
        assertFalse(signupResponse.contains("passwordHash"));

        EmailOtp storedOtp = otpStore.get(0);
        assertNotEquals(rawOtp, storedOtp.getOtpHash());
        assertTrue(passwordEncoder.matches(rawOtp, storedOtp.getOtpHash()));

        // Login blocked with 403 while unverified
        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "srabon-2022115890@cs.du.ac.bd",
                                  "password": "password123"
                                }
                                """))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.message").value("Please verify your university email before signing in"));

        // Verify with valid OTP returns 200 + JWT
        mockMvc.perform(post("/api/v1/auth/verify-email")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "srabon-2022115890@cs.du.ac.bd",
                                  "otp": "%s"
                                }
                                """, rawOtp)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.emailVerified").value(true));

        assertNotNull(storedOtp.getUsedAt());
        assertTrue(usersByEmail.get("srabon-2022115890@cs.du.ac.bd").isEmailVerified());

        // Verified user can now log in
        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "srabon-2022115890@cs.du.ac.bd",
                                  "password": "password123"
                                }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.emailVerified").value(true));
    }

    @Test
    @DisplayName("Wrong OTP increments attempts, locks after 5 failures, and expired OTP is rejected")
    void otpAttemptLimitAndExpiration() throws Exception {
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "student@eee.du.ac.bd",
                                  "password": "password123",
                                  "fullName": "EEE Student",
                                  "phone": "01812345678"
                                }
                                """))
                .andExpect(status().isCreated());

        String validOtp = lastSentOtp.get();
        String wrongOtp = validOtp.equals("000000") ? "111111" : "000000";

        for (int attempt = 1; attempt <= 5; attempt++) {
            mockMvc.perform(post("/api/v1/auth/verify-email")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(String.format("""
                                    {
                                      "email": "student@eee.du.ac.bd",
                                      "otp": "%s"
                                    }
                                    """, wrongOtp)))
                    .andExpect(status().isBadRequest());
            assertEquals(attempt, otpStore.get(0).getAttempts());
        }

        // After 5 wrong attempts, OTP is invalidated so even the previously valid OTP fails
        assertNotNull(otpStore.get(0).getUsedAt());
        mockMvc.perform(post("/api/v1/auth/verify-email")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "student@eee.du.ac.bd",
                                  "otp": "%s"
                                }
                                """, validOtp)))
                .andExpect(status().isBadRequest());

        // Test expired OTP rejection
        otpStore.get(0).setCreatedAt(Instant.now().minus(120, ChronoUnit.SECONDS));
        mockMvc.perform(post("/api/v1/auth/resend-otp")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "student@eee.du.ac.bd" }
                                """))
                .andExpect(status().isOk());

        String freshOtp = lastSentOtp.get();
        EmailOtp latest = otpStore.get(1);
        latest.setExpiresAt(Instant.now().minus(1, ChronoUnit.MINUTES));

        mockMvc.perform(post("/api/v1/auth/verify-email")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                {
                                  "email": "student@eee.du.ac.bd",
                                  "otp": "%s"
                                }
                                """, freshOtp)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Verification OTP has expired. Please request a new OTP."));
    }

    @Test
    @DisplayName("Resend enforces 60s cooldown (429) and re-registering unverified user invalidates old OTP")
    void resendCooldownAndUnverifiedReregistration() throws Exception {
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "pending@du.ac.bd",
                                  "password": "password123",
                                  "fullName": "Initial Name",
                                  "phone": "01912345678"
                                }
                                """))
                .andExpect(status().isCreated());

        String firstOtp = lastSentOtp.get();

        // Immediate resend blocked with 429
        mockMvc.perform(post("/api/v1/auth/resend-otp")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "pending@du.ac.bd" }
                                """))
                .andExpect(status().isTooManyRequests());

        // Simulate cooldown elapsed -> resend works
        otpStore.get(0).setCreatedAt(Instant.now().minus(61, ChronoUnit.SECONDS));
        mockMvc.perform(post("/api/v1/auth/resend-otp")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "email": "pending@du.ac.bd" }
                                """))
                .andExpect(status().isOk());

        assertNotNull(otpStore.get(0).getUsedAt());
        String secondOtp = lastSentOtp.get();

        // Re-registering unverified email updates account details and invalidates secondOtp
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "pending@du.ac.bd",
                                  "password": "newpassword123",
                                  "fullName": "Updated Name",
                                  "phone": "01912345678"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.data.fullName").value("Updated Name"))
                .andExpect(jsonPath("$.data.token").doesNotExist());

        String thirdOtp = lastSentOtp.get();
        assertNotNull(otpStore.get(1).getUsedAt());

        // Old OTP rejected, newest OTP accepted
        if (!firstOtp.equals(thirdOtp)) {
            mockMvc.perform(post("/api/v1/auth/verify-email")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(String.format("""
                                    { "email": "pending@du.ac.bd", "otp": "%s" }
                                    """, firstOtp)))
                    .andExpect(status().isBadRequest());
        }
        if (!secondOtp.equals(thirdOtp)) {
            mockMvc.perform(post("/api/v1/auth/verify-email")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(String.format("""
                                    { "email": "pending@du.ac.bd", "otp": "%s" }
                                    """, secondOtp)))
                    .andExpect(status().isBadRequest());
        }

        mockMvc.perform(post("/api/v1/auth/verify-email")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(String.format("""
                                { "email": "pending@du.ac.bd", "otp": "%s" }
                                """, thirdOtp)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.fullName").value("Updated Name"))
                .andExpect(jsonPath("$.data.emailVerified").value(true))
                .andExpect(jsonPath("$.data.token").isNotEmpty());
    }

    @Test
    @DisplayName("Hybrid EmailService runs Dev Fallback safely when SMTP empty and uses JavaMailSender when configured")
    void hybridEmailServiceModes() {
        JavaMailSender mailSender = Mockito.mock(JavaMailSender.class);

        EmailService fallbackService = new EmailService(mailSender, "", "", "");
        assertFalse(fallbackService.isSmtpConfigured());
        assertDoesNotThrow(() -> fallbackService.sendOtpEmail(
                "test@du.ac.bd", "Tester", "123456", OtpPurpose.SIGNUP_VERIFICATION, 10));
        verifyNoInteractions(mailSender);

        EmailService smtpService = new EmailService(mailSender, "noreply@gmail.com", "app-pass", "");
        assertTrue(smtpService.isSmtpConfigured());
        smtpService.sendOtpEmail("test@du.ac.bd", "Tester", "654321", OtpPurpose.SIGNUP_VERIFICATION, 10);

        ArgumentCaptor<SimpleMailMessage> msgCaptor = ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mailSender).send(msgCaptor.capture());
        SimpleMailMessage sent = msgCaptor.getValue();
        assertEquals("noreply@gmail.com", sent.getFrom());
        assertArrayEquals(new String[]{"test@du.ac.bd"}, sent.getTo());
        assertNotNull(sent.getText());
        assertTrue(sent.getText().contains("654321"));
    }

    @Test
    @DisplayName("Existing seeded account (e.g. student1@univ.edu) with emailVerified=true can still log in")
    void seededNonDuAccountLoginAllowed() throws Exception {
        User seeded = new User();
        seeded.setId(50L);
        seeded.setEmail("student1@univ.edu");
        seeded.setPasswordHash(passwordEncoder.encode("password123"));
        seeded.setFullName("Abrar Rahman");
        seeded.setRole(Role.PASSENGER);
        seeded.setEmailVerified(true);
        usersByEmail.put("student1@univ.edu", seeded);

        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "student1@univ.edu",
                                  "password": "password123"
                                }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.emailVerified").value(true));
    }
}
