package com.ekride.users;

import com.ekride.common.ApiResponse;
import com.ekride.security.CustomUserDetails;
import com.ekride.users.dto.UpdateProfileRequest;
import com.ekride.users.dto.UserProfileDto;
import jakarta.validation.Valid;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.Map;

@RestController
@RequestMapping("/api/v1/users")
public class UserController {
    private final UserService userService;

    public UserController(UserService userService) {
        this.userService = userService;
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<UserProfileDto>> getCurrentUser(
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        Long userId = requireAuthenticatedUserId(userDetails);
        return ResponseEntity.ok(ApiResponse.ok(userService.getProfileById(userId)));
    }

    @RequestMapping(value = "/me", method = {RequestMethod.PUT, RequestMethod.PATCH})
    public ResponseEntity<ApiResponse<UserProfileDto>> updateProfile(
            @AuthenticationPrincipal CustomUserDetails userDetails,
            @Valid @RequestBody UpdateProfileRequest request) {
        Long userId = requireAuthenticatedUserId(userDetails);
        UserProfileDto updated = userService.updateProfile(userId, request);
        return ResponseEntity.ok(ApiResponse.ok("Profile updated", updated));
    }

    @PostMapping(value = "/me/photo", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<ApiResponse<UserProfileDto>> uploadProfilePhoto(
            @AuthenticationPrincipal CustomUserDetails userDetails,
            @RequestParam("file") MultipartFile file) {
        Long userId = requireAuthenticatedUserId(userDetails);
        UserProfileDto updated = userService.uploadProfilePhoto(userId, file);
        return ResponseEntity.ok(ApiResponse.ok("Profile photo updated", updated));
    }

    @DeleteMapping("/me/photo")
    public ResponseEntity<ApiResponse<UserProfileDto>> deleteProfilePhoto(
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        Long userId = requireAuthenticatedUserId(userDetails);
        UserProfileDto updated = userService.deleteProfilePhoto(userId);
        return ResponseEntity.ok(ApiResponse.ok("Profile photo removed", updated));
    }

    @PostMapping("/switch-role")
    public ResponseEntity<ApiResponse<UserProfileDto>> switchRole(
            @AuthenticationPrincipal CustomUserDetails userDetails,
            @RequestBody Map<String, String> payload) {
        Long userId = requireAuthenticatedUserId(userDetails);
        String rawRole = payload != null ? payload.get("role") : null;
        if (rawRole == null || rawRole.trim().isEmpty()) {
            throw new IllegalArgumentException("Role is required");
        }
        Role newRole;
        try {
            newRole = Role.valueOf(rawRole.trim().toUpperCase());
        } catch (IllegalArgumentException ex) {
            throw new IllegalArgumentException("Invalid role: " + rawRole);
        }
        UserProfileDto updated = userService.switchRole(userId, newRole);
        return ResponseEntity.ok(ApiResponse.ok("Role switched to " + newRole, updated));
    }

    private Long requireAuthenticatedUserId(CustomUserDetails userDetails) {
        if (userDetails == null || userDetails.getId() == null) {
            throw new BadCredentialsException("Authentication required");
        }
        return userDetails.getId();
    }
}
