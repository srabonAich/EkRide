package com.ekride.users.dto;

import com.ekride.users.Role;
import com.ekride.users.User;

import java.math.BigDecimal;
import java.time.Instant;

/**
 * Safe public representation of a user profile (excludes passwordHash and internal status flags).
 */
public class UserProfileDto {
    private final Long id;
    private final String email;
    private final String fullName;
    private final String phone;
    private final String university;
    private final String studentId;
    private final String gender;
    private final String bio;
    private final String emergencyContact;
    private final String profilePhotoUrl;
    private final Role role;
    private final BigDecimal rating;
    private final boolean emailVerified;
    private final Instant createdAt;

    public UserProfileDto(
            Long id,
            String email,
            String fullName,
            String phone,
            String university,
            String studentId,
            String gender,
            String bio,
            String emergencyContact,
            String profilePhotoUrl,
            Role role,
            BigDecimal rating,
            boolean emailVerified,
            Instant createdAt) {
        this.id = id;
        this.email = email;
        this.fullName = fullName;
        this.phone = phone;
        this.university = university;
        this.studentId = studentId;
        this.gender = gender;
        this.bio = bio;
        this.emergencyContact = emergencyContact;
        this.profilePhotoUrl = profilePhotoUrl;
        this.role = role;
        this.rating = rating;
        this.emailVerified = emailVerified;
        this.createdAt = createdAt;
    }

    public static UserProfileDto from(User user) {
        return new UserProfileDto(
                user.getId(),
                user.getEmail(),
                user.getFullName(),
                user.getPhone(),
                user.getUniversity(),
                user.getStudentId(),
                user.getGender(),
                user.getBio(),
                user.getEmergencyContact(),
                user.getProfilePhotoUrl(),
                user.getRole(),
                user.getRating(),
                user.isEmailVerified(),
                user.getCreatedAt());
    }

    public Long getId() { return id; }
    public String getEmail() { return email; }
    public String getFullName() { return fullName; }
    public String getPhone() { return phone; }
    public String getUniversity() { return university; }
    public String getStudentId() { return studentId; }
    public String getGender() { return gender; }
    public String getBio() { return bio; }
    public String getEmergencyContact() { return emergencyContact; }
    public String getProfilePhotoUrl() { return profilePhotoUrl; }
    public Role getRole() { return role; }
    public BigDecimal getRating() { return rating; }
    public boolean isEmailVerified() { return emailVerified; }
    public Instant getCreatedAt() { return createdAt; }
}
