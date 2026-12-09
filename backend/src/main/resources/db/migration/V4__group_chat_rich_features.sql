-- V4__group_chat_rich_features.sql: Group Chat Only (2-6 riders) + Rich ChatBox Features

-- 1. User online presence & avatar support
ALTER TABLE users ADD COLUMN IF NOT EXISTS is_online BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE users ADD COLUMN IF NOT EXISTS last_seen_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP;
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_url VARCHAR(500);

-- 2. Seed missing candidate student peers so every corridor candidate maps 1-to-1 to a real user
INSERT INTO users (id, email, password_hash, full_name, phone, university, student_id, role, rating, active)
VALUES
(16, 'sadia@du.ac.bd', '$2a$10$CsJK2qdPhdLumZISawvknerVObDUY.rvoRFYGpYbibfyas8IRrMXO', 'Sadia Rahman', '+8801711000016', 'Dhaka University', 'DU-IBA-2022-031', 'PASSENGER', 4.95, true),
(17, 'abrar.fahim@iba-du.edu', '$2a$10$CsJK2qdPhdLumZISawvknerVObDUY.rvoRFYGpYbibfyas8IRrMXO', 'Abrar Fahim', '+8801711000017', 'IBA, University of Dhaka', 'DU-IBA-2021-009', 'PASSENGER', 4.91, true),
(18, 'mehjabin@northsouth.edu', '$2a$10$CsJK2qdPhdLumZISawvknerVObDUY.rvoRFYGpYbibfyas8IRrMXO', 'Mehjabin Chowdhury', '+8801711000018', 'North South University', 'NSU-BBA-2022-214', 'PASSENGER', 4.87, true),
(19, 'rafid@bracu.ac.bd', '$2a$10$CsJK2qdPhdLumZISawvknerVObDUY.rvoRFYGpYbibfyas8IRrMXO', 'Rafid Ahmed', '+8801711000019', 'BRAC University', 'BRAC-EEE-2021-055', 'PASSENGER', 4.93, true),
(20, 'tania@mirpur.edu.bd', '$2a$10$CsJK2qdPhdLumZISawvknerVObDUY.rvoRFYGpYbibfyas8IRrMXO', 'Tania Sultana', '+8801711000020', 'Mirpur College', 'MC-SOC-2022-072', 'PASSENGER', 4.70, true)
ON CONFLICT (email) DO UPDATE SET full_name = EXCLUDED.full_name, university = EXCLUDED.university;

-- Keep users sequence synchronized after explicit ID inserts
SELECT setval('users_id_seq', GREATEST((SELECT COALESCE(MAX(id), 1) FROM users), 20));
SELECT setval('rides_id_seq', GREATEST((SELECT COALESCE(MAX(id), 1) FROM rides), 120));

-- 3. Enforce Group Chat Only on conversations
ALTER TABLE conversations ADD COLUMN IF NOT EXISTS title VARCHAR(255);
UPDATE conversations SET type = 'GROUP' WHERE type != 'GROUP';
ALTER TABLE conversations ALTER COLUMN type SET DEFAULT 'GROUP';

-- 4. Rich message columns (edit, delete for everyone, reply, attachments)
ALTER TABLE messages ALTER COLUMN content DROP NOT NULL;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS edited BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS edited_at TIMESTAMP WITH TIME ZONE;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS deleted_for_everyone BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS deleted_by_user_id BIGINT REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS reply_to_message_id BIGINT REFERENCES messages(id) ON DELETE SET NULL;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS reply_to_sender_name VARCHAR(255);
ALTER TABLE messages ADD COLUMN IF NOT EXISTS reply_to_text VARCHAR(500);
ALTER TABLE messages ADD COLUMN IF NOT EXISTS attachment_id BIGINT;

-- 5. Message Attachments table (images, documents, voice audio)
CREATE TABLE IF NOT EXISTS message_attachments (
    id BIGSERIAL PRIMARY KEY,
    conversation_id BIGINT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    uploader_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    file_name VARCHAR(500) NOT NULL,
    content_type VARCHAR(255) NOT NULL,
    file_size BIGINT NOT NULL,
    file_data BYTEA NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 6. Message Reactions table (emoji per user per message)
CREATE TABLE IF NOT EXISTS message_reactions (
    id BIGSERIAL PRIMARY KEY,
    message_id BIGINT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    emoji VARCHAR(32) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_msg_user_reaction UNIQUE (message_id, user_id)
);

-- 7. Delete-for-me per-user visibility table
CREATE TABLE IF NOT EXISTS message_hidden_for (
    id BIGSERIAL PRIMARY KEY,
    message_id BIGINT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    hidden_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_msg_hidden_user UNIQUE (message_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_reactions_message ON message_reactions(message_id);
CREATE INDEX IF NOT EXISTS idx_hidden_msg_user ON message_hidden_for(user_id, message_id);
CREATE INDEX IF NOT EXISTS idx_attachments_conv ON message_attachments(conversation_id);
