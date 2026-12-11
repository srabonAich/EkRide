package com.ekride.users;

import com.ekride.auth.AuthController;
import com.ekride.auth.dto.AuthRequest;
import com.ekride.auth.dto.AuthResponse;
import com.ekride.auth.dto.RegisterRequest;
import com.ekride.common.ApiResponse;
import com.ekride.messenger.dto.MessageDto;
import com.ekride.messenger.dto.ParticipantDto;
import com.ekride.messenger.model.ConversationParticipant;
import com.ekride.messenger.model.Message;
import com.ekride.messenger.model.MessageType;
import com.ekride.messenger.model.ParticipantRole;
import com.ekride.messenger.service.ConversationService;
import com.ekride.security.JwtService;
import com.ekride.users.dto.UpdateProfileRequest;
import com.ekride.users.dto.UserProfileDto;
import com.ekride.users.validation.PhoneNumberUtils;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.mockito.Mockito;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class AuthAndProfileTest {

    private static final byte[] MINIMAL_PNG = new byte[]{
            (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A,
            0x00, 0x00, 0x00, 0x0D, 'I', 'H', 'D', 'R'
    };

    private static final byte[] MINIMAL_JPEG = new byte[]{
            (byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0, 0x00, 0x10
    };

    @TempDir
    Path tempDir;

    private UserRepository userRepository;
    private AvatarStorageService avatarStorageService;
    private UserService userService;
    private AuthenticationManager authenticationManager;
    private PasswordEncoder passwordEncoder;
    private JwtService jwtService;
    private AuthController authController;
    private ObjectMapper objectMapper;

    @BeforeEach
    void setUp() {
        userRepository = Mockito.mock(UserRepository.class);
        avatarStorageService = new AvatarStorageService(tempDir.toString());
        userService = new UserService(userRepository, avatarStorageService);
        authenticationManager = Mockito.mock(AuthenticationManager.class);
        passwordEncoder = new BCryptPasswordEncoder();
        jwtService = new JwtService("404E635266556A586E3272357538782F413F4428472B4B6250645367566B5970", 86400000L);
        authController = new AuthController(authenticationManager, userRepository, userService, passwordEncoder, jwtService);
        objectMapper = new ObjectMapper().registerModule(new JavaTimeModule());
    }

    @Test
    @DisplayName("User entity and UserProfileDto never serialize passwordHash")
    void passwordHashNeverSerialized() throws Exception {
        User user = new User();
        user.setId(1L);
        user.setEmail("alice@univ.edu");
        user.setPasswordHash("$2a$10$secretHashValue");
        user.setFullName("Alice Rahman");
        user.setProfilePhotoUrl("/uploads/avatars/sample.png");
        user.setRole(Role.PASSENGER);

        String userJson = objectMapper.writeValueAsString(user);
        String dtoJson = objectMapper.writeValueAsString(UserProfileDto.from(user));

        assertFalse(userJson.contains("passwordHash"));
        assertFalse(userJson.contains("secretHashValue"));
        assertFalse(dtoJson.contains("passwordHash"));
        assertFalse(dtoJson.contains("secretHashValue"));
        assertTrue(dtoJson.contains("/uploads/avatars/sample.png"));
    }

    @Test
    @DisplayName("Bangladesh phone validation accepts 11-digit formats and rejects invalid lengths/prefixes")
    void bangladeshPhoneValidationAndNormalization() {
        assertEquals("+8801712345678", PhoneNumberUtils.normalizeAndValidateBangladeshPhone("01712345678"));
        assertEquals("+8801712345678", PhoneNumberUtils.normalizeAndValidateBangladeshPhone("+8801712345678"));
        assertEquals("+8801712345678", PhoneNumberUtils.normalizeAndValidateBangladeshPhone("8801712345678"));
        assertEquals("+8801912345678", PhoneNumberUtils.normalizeAndValidateBangladeshPhone(" 019 1234-5678 "));
        assertNull(PhoneNumberUtils.normalizeAndValidateBangladeshPhone("   "));
        assertNull(PhoneNumberUtils.normalizeAndValidateBangladeshPhone(null));

        assertThrows(IllegalArgumentException.class,
                () -> PhoneNumberUtils.normalizeAndValidateBangladeshPhone("0171234567"));   // 10 digits
        assertThrows(IllegalArgumentException.class,
                () -> PhoneNumberUtils.normalizeAndValidateBangladeshPhone("+880171234567")); // 10 digits intl
        assertThrows(IllegalArgumentException.class,
                () -> PhoneNumberUtils.normalizeAndValidateBangladeshPhone("017123456789")); // 12 digits
        assertThrows(IllegalArgumentException.class,
                () -> PhoneNumberUtils.normalizeAndValidateBangladeshPhone("01212345678"));  // invalid prefix
        assertThrows(IllegalArgumentException.class,
                () -> PhoneNumberUtils.normalizeAndValidateBangladeshPhone("+14155551234")); // non-BD
    }

    @Test
    @DisplayName("Register normalizes BD phone, hashes password, and returns 201 with JWT")
    void registerSuccess() {
        RegisterRequest req = new RegisterRequest();
        req.setEmail("  NewUser@Univ.edu ");
        req.setPassword("secret123");
        req.setFullName("New Student");
        req.setPhone(" 01711223344 ");
        req.setUniversity("BUET");
        req.setGender("Female");
        req.setBio("CS undergrad");
        req.setEmergencyContact("+8801700000099");

        when(userRepository.existsByEmail("newuser@univ.edu")).thenReturn(false);
        when(userRepository.existsByPhone("+8801711223344")).thenReturn(false);
        when(userRepository.save(any(User.class))).thenAnswer(inv -> {
            User saved = inv.getArgument(0);
            saved.setId(99L);
            return saved;
        });

        ResponseEntity<ApiResponse<AuthResponse>> resp = authController.register(req);

        assertEquals(HttpStatus.CREATED, resp.getStatusCode());
        assertNotNull(resp.getBody());
        assertTrue(resp.getBody().isSuccess());
        AuthResponse data = resp.getBody().getData();
        assertNotNull(data.getToken());
        assertEquals("newuser@univ.edu", data.getEmail());
        assertEquals("+8801711223344", data.getPhone());
        assertEquals("Female", data.getGender());
        assertEquals("CS undergrad", data.getBio());
        assertEquals("+8801700000099", data.getEmergencyContact());
    }

    @Test
    @DisplayName("Register rejects duplicate email, duplicate normalized BD phone, and ADMIN role")
    void registerRejections() {
        RegisterRequest req = new RegisterRequest();
        req.setEmail("dup@univ.edu");
        req.setPassword("secret123");
        req.setFullName("Dup User");
        req.setPhone("01711000001");

        when(userRepository.existsByEmail("dup@univ.edu")).thenReturn(true);
        assertThrows(IllegalStateException.class, () -> authController.register(req));

        when(userRepository.existsByEmail("dup@univ.edu")).thenReturn(false);
        when(userRepository.existsByPhone("+8801711000001")).thenReturn(true);
        assertThrows(IllegalStateException.class, () -> authController.register(req));

        req.setRole(Role.ADMIN);
        assertThrows(IllegalArgumentException.class, () -> authController.register(req));
    }

    @Test
    @DisplayName("Login verifies credentials and rejects bad password")
    void loginSuccessAndFailure() {
        User user = new User();
        user.setId(10L);
        user.setEmail("student1@univ.edu");
        user.setPasswordHash(passwordEncoder.encode("password123"));
        user.setFullName("Abrar Rahman");
        user.setRole(Role.PASSENGER);

        AuthRequest valid = new AuthRequest();
        valid.setEmail("student1@univ.edu");
        valid.setPassword("password123");

        when(userRepository.findByEmail("student1@univ.edu")).thenReturn(Optional.of(user));
        ResponseEntity<ApiResponse<AuthResponse>> resp = authController.login(valid);
        assertEquals(HttpStatus.OK, resp.getStatusCode());
        assertNotNull(resp.getBody().getData().getToken());

        AuthRequest wrong = new AuthRequest();
        wrong.setEmail("student1@univ.edu");
        wrong.setPassword("wrong");
        when(authenticationManager.authenticate(any(UsernamePasswordAuthenticationToken.class)))
                .thenThrow(new BadCredentialsException("Bad credentials"));
        assertThrows(BadCredentialsException.class, () -> authController.login(wrong));
    }

    @Test
    @DisplayName("UpdateProfile normalizes BD phone, updates safe fields, and blocks restricted fields")
    void updateProfileSafeAndRestricted() throws Exception {
        User existing = new User();
        existing.setId(5L);
        existing.setEmail("student5@univ.edu");
        existing.setPasswordHash("$2a$10$original");
        existing.setFullName("Old Name");
        existing.setRole(Role.PASSENGER);

        when(userRepository.findById(5L)).thenReturn(Optional.of(existing));
        when(userRepository.save(any(User.class))).thenAnswer(inv -> inv.getArgument(0));

        UpdateProfileRequest validReq = objectMapper.readValue("""
                {
                  "fullName": "Updated Name",
                  "phone": "01799999999",
                  "gender": "Non-binary",
                  "bio": "Daily commuter",
                  "institution": "Dhaka University",
                  "emergencyContact": "+8801811111111"
                }
                """, UpdateProfileRequest.class);

        UserProfileDto updated = userService.updateProfile(5L, validReq);
        assertEquals("Updated Name", updated.getFullName());
        assertEquals("+8801799999999", updated.getPhone());
        assertEquals("Non-binary", updated.getGender());
        assertEquals("Daily commuter", updated.getBio());
        assertEquals("Dhaka University", updated.getUniversity());
        assertEquals("+8801811111111", updated.getEmergencyContact());

        UpdateProfileRequest restrictedReq = objectMapper.readValue("""
                {
                  "fullName": "Hacker",
                  "role": "ADMIN",
                  "passwordHash": "override"
                }
                """, UpdateProfileRequest.class);

        IllegalArgumentException ex = assertThrows(
                IllegalArgumentException.class,
                () -> userService.updateProfile(5L, restrictedReq));
        assertTrue(ex.getMessage().contains("restricted fields"));
        assertThrows(IllegalArgumentException.class, () -> userService.switchRole(5L, Role.ADMIN));
    }

    @Test
    @DisplayName("Photo upload saves valid image, replaces old file, rejects invalid/oversized files, and delete clears it")
    void photoUploadReplaceDeleteAndValidation() {
        User user = new User();
        user.setId(7L);
        user.setEmail("photo@univ.edu");
        user.setPasswordHash("$2a$10$hash");
        user.setFullName("Photo Tester");
        user.setRole(Role.PASSENGER);

        when(userRepository.findById(7L)).thenReturn(Optional.of(user));
        when(userRepository.save(any(User.class))).thenAnswer(inv -> inv.getArgument(0));

        MockMultipartFile pngFile = new MockMultipartFile("file", "avatar.png", "image/png", MINIMAL_PNG);
        UserProfileDto firstUpload = userService.uploadProfilePhoto(7L, pngFile);
        assertNotNull(firstUpload.getProfilePhotoUrl());
        assertTrue(firstUpload.getProfilePhotoUrl().startsWith("/uploads/avatars/"));
        String firstFilename = firstUpload.getProfilePhotoUrl().replace("/uploads/avatars/", "");
        assertTrue(Files.exists(tempDir.resolve(firstFilename)));
        assertNotNull(avatarStorageService.loadAvatar(firstFilename));

        MockMultipartFile jpgFile = new MockMultipartFile("file", "avatar.jpg", "image/jpeg", MINIMAL_JPEG);
        UserProfileDto secondUpload = userService.uploadProfilePhoto(7L, jpgFile);
        assertNotEquals(firstUpload.getProfilePhotoUrl(), secondUpload.getProfilePhotoUrl());
        assertFalse(Files.exists(tempDir.resolve(firstFilename)));
        String secondFilename = secondUpload.getProfilePhotoUrl().replace("/uploads/avatars/", "");
        assertTrue(Files.exists(tempDir.resolve(secondFilename)));

        // Reject invalid file content
        MockMultipartFile textFile = new MockMultipartFile("file", "evil.png", "image/png", "<svg></svg>".getBytes());
        assertThrows(IllegalArgumentException.class, () -> userService.uploadProfilePhoto(7L, textFile));

        // Reject oversized > 2 MB
        byte[] oversized = new byte[(int) AvatarStorageService.MAX_AVATAR_BYTES + 1];
        System.arraycopy(MINIMAL_PNG, 0, oversized, 0, MINIMAL_PNG.length);
        MockMultipartFile bigFile = new MockMultipartFile("file", "big.png", "image/png", oversized);
        assertThrows(IllegalArgumentException.class, () -> userService.uploadProfilePhoto(7L, bigFile));

        // Reject path traversal
        assertThrows(IllegalArgumentException.class, () -> avatarStorageService.loadAvatar("../secret.txt"));

        // Delete removes file and clears URL
        UserProfileDto afterDelete = userService.deleteProfilePhoto(7L);
        assertNull(afterDelete.getProfilePhotoUrl());
        assertFalse(Files.exists(tempDir.resolve(secondFilename)));
    }

    @Test
    @DisplayName("Messenger DTOs expose profilePhotoUrl and photo updates broadcast PARTICIPANT_UPDATED")
    void messengerDtosAndBroadcastIncludeProfilePhotoUrl() {
        User user = new User();
        user.setId(2L);
        user.setEmail("nusrat@univ.edu");
        user.setFullName("Nusrat Jahan");
        user.setProfilePhotoUrl("/uploads/avatars/nusrat.png");

        ConversationParticipant cp = new ConversationParticipant(10L, 2L, ParticipantRole.SEEKER);
        ParticipantDto participantDto = ParticipantDto.fromEntity(cp, user);
        assertEquals("/uploads/avatars/nusrat.png", participantDto.getProfilePhotoUrl());
        assertEquals("/uploads/avatars/nusrat.png", participantDto.getAvatarUrl());

        Message msg = new Message();
        msg.setId(55L);
        msg.setConversationId(10L);
        msg.setSenderId(2L);
        msg.setMessageType(MessageType.TEXT);
        msg.setContent("Hello");
        MessageDto msgDto = MessageDto.fromEntity(
                msg, "Nusrat Jahan", "nusrat@univ.edu", "/uploads/avatars/nusrat.png",
                ParticipantRole.SEEKER, "read", null, null);
        assertEquals("/uploads/avatars/nusrat.png", msgDto.getSenderProfilePhotoUrl());

        ConversationService mockConversationService = Mockito.mock(ConversationService.class);
        UserService wiredUserService = new UserService(userRepository, avatarStorageService, mockConversationService);
        when(userRepository.findById(2L)).thenReturn(Optional.of(user));
        when(userRepository.save(any(User.class))).thenAnswer(inv -> inv.getArgument(0));

        MockMultipartFile pngFile = new MockMultipartFile("file", "avatar.png", "image/png", MINIMAL_PNG);
        wiredUserService.uploadProfilePhoto(2L, pngFile);
        verify(mockConversationService).broadcastParticipantProfileUpdated(2L);
    }
}
