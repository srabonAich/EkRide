package com.ekride.users;

import com.ekride.messenger.service.ConversationService;
import com.ekride.users.dto.UpdateProfileRequest;
import com.ekride.users.dto.UserProfileDto;
import com.ekride.users.validation.PhoneNumberUtils;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

@Service
public class UserService {
    private final UserRepository userRepository;
    private final AvatarStorageService avatarStorageService;
    private final ConversationService conversationService;

    public UserService(UserRepository userRepository) {
        this(userRepository, null, null);
    }

    public UserService(UserRepository userRepository, AvatarStorageService avatarStorageService) {
        this(userRepository, avatarStorageService, null);
    }

    @Autowired
    public UserService(
            UserRepository userRepository,
            AvatarStorageService avatarStorageService,
            ConversationService conversationService) {
        this.userRepository = userRepository;
        this.avatarStorageService = avatarStorageService;
        this.conversationService = conversationService;
    }

    public User getById(Long id) {
        return userRepository.findById(id)
                .orElseThrow(() -> new IllegalArgumentException("User not found with id: " + id));
    }

    public UserProfileDto getProfileById(Long id) {
        return UserProfileDto.from(getById(id));
    }

    public User getByEmail(String email) {
        return userRepository.findByEmail(email)
                .orElseThrow(() -> new IllegalArgumentException("User not found with email: " + email));
    }

    /**
     * Validates an optional Bangladesh mobile number and normalizes it to +8801XXXXXXXXX.
     */
    public String normalizeAndValidatePhone(String rawPhone) {
        return PhoneNumberUtils.normalizeAndValidateBangladeshPhone(rawPhone);
    }

    public String normalizeOptionalText(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }

    @Transactional
    public UserProfileDto updateProfile(Long userId, UpdateProfileRequest request) {
        if (!request.getAttemptedRestrictedFields().isEmpty()) {
            throw new IllegalArgumentException(
                    "Cannot update restricted fields: " + String.join(", ", request.getAttemptedRestrictedFields()));
        }

        User user = getById(userId);

        if (request.getFullName() != null) {
            String trimmedName = request.getFullName().trim();
            if (trimmedName.isEmpty()) {
                throw new IllegalArgumentException("Full name cannot be blank");
            }
            if (trimmedName.length() < 2) {
                throw new IllegalArgumentException("Full name must be at least 2 characters");
            }
            user.setFullName(trimmedName);
        }

        if (request.getPhone() != null) {
            String normalizedPhone = normalizeAndValidatePhone(request.getPhone());
            if (normalizedPhone != null && userRepository.existsByPhoneAndIdNot(normalizedPhone, userId)) {
                throw new IllegalStateException("An account with this phone number already exists");
            }
            user.setPhone(normalizedPhone);
        }

        String universityInput = request.getUniversity() != null ? request.getUniversity() : request.getInstitution();
        if (universityInput != null) {
            user.setUniversity(normalizeOptionalText(universityInput));
        }

        if (request.getStudentId() != null) {
            user.setStudentId(normalizeOptionalText(request.getStudentId()));
        }

        if (request.getGender() != null) {
            user.setGender(normalizeOptionalText(request.getGender()));
        }

        if (request.getBio() != null) {
            user.setBio(normalizeOptionalText(request.getBio()));
        }

        if (request.getEmergencyContact() != null) {
            user.setEmergencyContact(normalizeOptionalText(request.getEmergencyContact()));
        }

        User saved = userRepository.save(user);
        notifyConversationParticipants(userId);
        return UserProfileDto.from(saved);
    }

    @Transactional
    public UserProfileDto uploadProfilePhoto(Long userId, MultipartFile file) {
        if (avatarStorageService == null) {
            throw new IllegalStateException("Avatar storage service is unavailable");
        }
        User user = getById(userId);
        String previousUrl = user.getProfilePhotoUrl();
        String newUrl = avatarStorageService.saveAvatar(file);
        user.setProfilePhotoUrl(newUrl);
        User saved = userRepository.save(user);
        if (previousUrl != null && !previousUrl.equals(newUrl)) {
            avatarStorageService.deleteAvatarByUrl(previousUrl);
        }
        notifyConversationParticipants(userId);
        return UserProfileDto.from(saved);
    }

    @Transactional
    public UserProfileDto deleteProfilePhoto(Long userId) {
        User user = getById(userId);
        String previousUrl = user.getProfilePhotoUrl();
        user.setProfilePhotoUrl(null);
        User saved = userRepository.save(user);
        if (avatarStorageService != null && previousUrl != null) {
            avatarStorageService.deleteAvatarByUrl(previousUrl);
        }
        notifyConversationParticipants(userId);
        return UserProfileDto.from(saved);
    }

    private void notifyConversationParticipants(Long userId) {
        if (conversationService != null) {
            conversationService.broadcastParticipantProfileUpdated(userId);
        }
    }

    @Transactional
    public UserProfileDto switchRole(Long userId, Role newRole) {
        if (newRole != Role.PASSENGER && newRole != Role.DRIVER) {
            throw new IllegalArgumentException("Role can only be switched between PASSENGER and DRIVER");
        }
        User user = getById(userId);
        user.setRole(newRole);
        return UserProfileDto.from(userRepository.save(user));
    }
}
