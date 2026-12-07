package com.ekride.users;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.core.io.Resource;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

@Service
public class AvatarStorageService {
    public static final long MAX_AVATAR_BYTES = 2L * 1024L * 1024L;
    public static final String AVATAR_URL_PREFIX = "/uploads/avatars/";
    private static final Pattern SAFE_FILENAME_PATTERN =
            Pattern.compile("^[a-fA-F0-9-]{36}\\.(jpg|png|webp)$");
    private static final Set<String> ALLOWED_CONTENT_TYPES = Set.of(
            "image/jpeg",
            "image/jpg",
            "image/png",
            "image/webp",
            "application/octet-stream"
    );

    private final Path rootDir;

    public AvatarStorageService(
            @Value("${ekride.upload.avatar-dir:uploads/avatars}") String avatarDir) {
        this.rootDir = Paths.get(avatarDir).toAbsolutePath().normalize();
    }

    public String saveAvatar(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new IllegalArgumentException("Please select an image file to upload");
        }
        if (file.getSize() > MAX_AVATAR_BYTES) {
            throw new IllegalArgumentException("Profile photo must not exceed 2 MB");
        }

        String contentType = file.getContentType();
        if (contentType != null && !contentType.isBlank()) {
            String normalizedType = contentType.trim().toLowerCase(Locale.ROOT);
            if (!ALLOWED_CONTENT_TYPES.contains(normalizedType)) {
                throw new IllegalArgumentException("Only JPEG, PNG, and WebP images are allowed");
            }
        }

        final byte[] bytes;
        try {
            bytes = file.getBytes();
        } catch (IOException ex) {
            throw new IllegalStateException("Failed to read uploaded image");
        }

        if (bytes.length == 0) {
            throw new IllegalArgumentException("Please select a non-empty image file");
        }
        if (bytes.length > MAX_AVATAR_BYTES) {
            throw new IllegalArgumentException("Profile photo must not exceed 2 MB");
        }

        String extension = detectImageExtension(bytes);
        String filename = UUID.randomUUID() + extension;

        try {
            Files.createDirectories(rootDir);
            Path target = rootDir.resolve(filename).normalize();
            if (!target.startsWith(rootDir)) {
                throw new IllegalArgumentException("Invalid upload path");
            }
            Files.write(target, bytes);
            return AVATAR_URL_PREFIX + filename;
        } catch (IOException ex) {
            throw new IllegalStateException("Failed to store profile photo");
        }
    }

    public void deleteAvatarByUrl(String profilePhotoUrl) {
        if (profilePhotoUrl == null || !profilePhotoUrl.startsWith(AVATAR_URL_PREFIX)) {
            return;
        }
        String filename = profilePhotoUrl.substring(AVATAR_URL_PREFIX.length());
        if (!SAFE_FILENAME_PATTERN.matcher(filename).matches()) {
            return;
        }
        Path target = rootDir.resolve(filename).normalize();
        if (!target.startsWith(rootDir)) {
            return;
        }
        try {
            Files.deleteIfExists(target);
        } catch (IOException ignored) {
            // Best-effort cleanup of stale avatar files
        }
    }

    public LoadedAvatar loadAvatar(String filename) {
        if (filename == null || !SAFE_FILENAME_PATTERN.matcher(filename).matches()) {
            throw new IllegalArgumentException("Invalid avatar filename");
        }
        Path target = rootDir.resolve(filename).normalize();
        if (!target.startsWith(rootDir) || !Files.isRegularFile(target) || !Files.isReadable(target)) {
            return null;
        }
        try {
            byte[] bytes = Files.readAllBytes(target);
            MediaType mediaType = mediaTypeForFilename(filename);
            return new LoadedAvatar(new ByteArrayResource(bytes), mediaType);
        } catch (IOException ex) {
            return null;
        }
    }

    private String detectImageExtension(byte[] bytes) {
        if (bytes.length >= 3
                && (bytes[0] & 0xFF) == 0xFF
                && (bytes[1] & 0xFF) == 0xD8
                && (bytes[2] & 0xFF) == 0xFF) {
            return ".jpg";
        }
        if (bytes.length >= 8
                && (bytes[0] & 0xFF) == 0x89
                && bytes[1] == 'P'
                && bytes[2] == 'N'
                && bytes[3] == 'G'
                && bytes[4] == 0x0D
                && bytes[5] == 0x0A
                && bytes[6] == 0x1A
                && bytes[7] == 0x0A) {
            return ".png";
        }
        if (bytes.length >= 12
                && bytes[0] == 'R'
                && bytes[1] == 'I'
                && bytes[2] == 'F'
                && bytes[3] == 'F'
                && bytes[8] == 'W'
                && bytes[9] == 'E'
                && bytes[10] == 'B'
                && bytes[11] == 'P') {
            return ".webp";
        }
        throw new IllegalArgumentException("Only JPEG, PNG, and WebP images are allowed");
    }

    private MediaType mediaTypeForFilename(String filename) {
        String lower = filename.toLowerCase(Locale.ROOT);
        if (lower.endsWith(".png")) {
            return MediaType.IMAGE_PNG;
        }
        if (lower.endsWith(".webp")) {
            return MediaType.parseMediaType("image/webp");
        }
        return MediaType.IMAGE_JPEG;
    }

    public record LoadedAvatar(Resource resource, MediaType mediaType) {}
}
