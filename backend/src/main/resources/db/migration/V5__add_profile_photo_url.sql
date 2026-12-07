-- V5__add_profile_photo_url.sql: Add nullable profile_photo_url column to users

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS profile_photo_url VARCHAR(500);
