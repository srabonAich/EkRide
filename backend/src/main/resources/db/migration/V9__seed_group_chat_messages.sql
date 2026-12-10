-- V7__seed_group_chat_messages.sql: Seed realistic messages from other group members so UI shows multi-user group chat bubbles, replies, edits, and reactions

-- Ensure Nusrat (2) and Tanvir (3) show realistic online/presence status
UPDATE users SET is_online = true, last_seen_at = CURRENT_TIMESTAMP WHERE id = 2;
UPDATE users SET is_online = false, last_seen_at = CURRENT_TIMESTAMP - INTERVAL '12 minutes' WHERE id = 3;

-- Add Tanvir (3) to Ride #1 group if not already present (3-member group demo)
INSERT INTO conversation_participants (conversation_id, user_id, role, joined_at)
VALUES (1, 3, 'SEEKER', CURRENT_TIMESTAMP - INTERVAL '2 hours')
ON CONFLICT (conversation_id, user_id) DO NOTHING;

-- Insert sample messages from Nusrat Jahan (id=2) and Tanvir Hasan (id=3) into Conversation #1 (Curzon Hall -> Road 11)
INSERT INTO messages (conversation_id, sender_id, message_type, content, edited, created_at)
SELECT 1, 2, 'TEXT', 'Assalamu Alaikum! Ami Curzon Hall main gate er samne dariye achi. Tomra kothay?', false, CURRENT_TIMESTAMP - INTERVAL '45 minutes'
WHERE EXISTS (SELECT 1 FROM conversations WHERE id = 1);

INSERT INTO messages (conversation_id, sender_id, message_type, content, edited, created_at)
SELECT 1, 3, 'TEXT', 'Ami Shahbagh National Museum gate e wait kortechi. Car ashle janio!', false, CURRENT_TIMESTAMP - INTERVAL '38 minutes'
WHERE EXISTS (SELECT 1 FROM conversations WHERE id = 1);

INSERT INTO messages (conversation_id, sender_id, message_type, content, edited, edited_at, created_at)
SELECT 1, 2, 'TEXT', 'Okay fine! Driver bollo 5 minute er moddhe Curzon gate e pouchabe.', true, CURRENT_TIMESTAMP - INTERVAL '30 minutes', CURRENT_TIMESTAMP - INTERVAL '32 minutes'
WHERE EXISTS (SELECT 1 FROM conversations WHERE id = 1);

-- Add a sample reply from Tanvir to Nusrat's first message
INSERT INTO messages (conversation_id, sender_id, message_type, content, reply_to_message_id, reply_to_sender_name, reply_to_text, created_at)
SELECT 1, 3, 'TEXT', 'Great, ami road er left side e achi.', m.id, 'Nusrat Jahan', m.content, CURRENT_TIMESTAMP - INTERVAL '25 minutes'
FROM messages m
WHERE m.conversation_id = 1 AND m.sender_id = 2
ORDER BY m.id ASC
LIMIT 1;

-- Add emoji reactions from Nusrat and Tanvir on messages in Conversation #1
INSERT INTO message_reactions (message_id, user_id, emoji)
SELECT m.id, 3, '👍'
FROM messages m
WHERE m.conversation_id = 1 AND m.sender_id = 2
ORDER BY m.id ASC
LIMIT 1
ON CONFLICT (message_id, user_id) DO NOTHING;

INSERT INTO message_reactions (message_id, user_id, emoji)
SELECT m.id, 2, '❤️'
FROM messages m
WHERE m.conversation_id = 1 AND m.sender_id = 3
ORDER BY m.id DESC
LIMIT 1
ON CONFLICT (message_id, user_id) DO NOTHING;

-- Update sequence
SELECT setval('messages_id_seq', COALESCE((SELECT MAX(id) FROM messages), 1));
SELECT setval('message_reactions_id_seq', COALESCE((SELECT MAX(id) FROM message_reactions), 1));
SELECT setval('conversation_participants_id_seq', COALESCE((SELECT MAX(id) FROM conversation_participants), 1));
