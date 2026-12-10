-- V6__sync_all_sequences.sql: Reset PostgreSQL BIGSERIAL sequences after seeded explicit ID inserts
SELECT setval('users_id_seq', COALESCE((SELECT MAX(id) FROM users), 1));
SELECT setval('rides_id_seq', COALESCE((SELECT MAX(id) FROM rides), 1));
SELECT setval('bookings_id_seq', COALESCE((SELECT MAX(id) FROM bookings), 1));
SELECT setval('ride_stops_id_seq', COALESCE((SELECT MAX(id) FROM ride_stops), 1));
SELECT setval('conversations_id_seq', COALESCE((SELECT MAX(id) FROM conversations), 1));
SELECT setval('conversation_participants_id_seq', COALESCE((SELECT MAX(id) FROM conversation_participants), 1));
SELECT setval('messages_id_seq', COALESCE((SELECT MAX(id) FROM messages), 1));
SELECT setval('message_attachments_id_seq', COALESCE((SELECT MAX(id) FROM message_attachments), 1));
SELECT setval('message_reactions_id_seq', COALESCE((SELECT MAX(id) FROM message_reactions), 1));
SELECT setval('message_hidden_for_id_seq', COALESCE((SELECT MAX(id) FROM message_hidden_for), 1));
