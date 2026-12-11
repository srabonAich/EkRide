package com.ekride.users.dto;

import com.ekride.users.validation.BangladeshPhone;
import com.fasterxml.jackson.annotation.JsonAnySetter;
import jakarta.validation.constraints.Size;

import java.util.LinkedHashSet;
import java.util.Set;

/**
 * Validated request payload for updating safe profile fields on /api/v1/users/me.
 * Sensitive fields (password, passwordHash, role, active, rating, profilePhotoUrl) are tracked and rejected.
 */
public class UpdateProfileRequest {
    private static final Set<String> RESTRICTED_FIELDS = Set.of(
            "password", "passwordHash", "password_hash", "role", "active", "isActive", "rating",
            "profilePhotoUrl", "profile_photo_url", "emailVerified", "email_verified"
    );

    @Size(max = 100, message = "Full name must not exceed 100 characters")
    private String fullName;

    @Size(max = 30, message = "Phone number must not exceed 30 characters")
    @BangladeshPhone
    private String phone;

    @Size(max = 255, message = "University/institution must not exceed 255 characters")
    private String university;

    @Size(max = 255, message = "Institution must not exceed 255 characters")
    private String institution;

    @Size(max = 100, message = "Student ID must not exceed 100 characters")
    private String studentId;

    @Size(max = 30, message = "Gender must not exceed 30 characters")
    private String gender;

    @Size(max = 500, message = "Bio must not exceed 500 characters")
    private String bio;

    @Size(max = 100, message = "Emergency contact must not exceed 100 characters")
    private String emergencyContact;

    private final Set<String> attemptedRestrictedFields = new LinkedHashSet<>();

    @JsonAnySetter
    public void captureUnknownField(String name, Object value) {
        if (RESTRICTED_FIELDS.contains(name)) {
            attemptedRestrictedFields.add(name);
        }
    }

    public Set<String> getAttemptedRestrictedFields() {
        return attemptedRestrictedFields;
    }

    public String getFullName() { return fullName; }
    public void setFullName(String fullName) { this.fullName = fullName; }
    public String getPhone() { return phone; }
    public void setPhone(String phone) { this.phone = phone; }
    public String getUniversity() { return university; }
    public void setUniversity(String university) { this.university = university; }
    public String getInstitution() { return institution; }
    public void setInstitution(String institution) { this.institution = institution; }
    public String getStudentId() { return studentId; }
    public void setStudentId(String studentId) { this.studentId = studentId; }
    public String getGender() { return gender; }
    public void setGender(String gender) { this.gender = gender; }
    public String getBio() { return bio; }
    public void setBio(String bio) { this.bio = bio; }
    public String getEmergencyContact() { return emergencyContact; }
    public void setEmergencyContact(String emergencyContact) { this.emergencyContact = emergencyContact; }
}
