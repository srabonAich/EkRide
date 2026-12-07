-- V4__add_user_profile_fields.sql: Add optional profile fields and unique non-empty phone index

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS gender VARCHAR(30),
    ADD COLUMN IF NOT EXISTS bio VARCHAR(500),
    ADD COLUMN IF NOT EXISTS emergency_contact VARCHAR(100);

CREATE UNIQUE INDEX IF NOT EXISTS uk_users_phone_nonempty
    ON users (phone)
    WHERE phone IS NOT NULL AND btrim(phone) <> '';
