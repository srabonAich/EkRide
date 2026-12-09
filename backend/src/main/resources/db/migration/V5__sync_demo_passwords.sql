-- V5__sync_demo_passwords.sql: Ensure all seeded demo student accounts use the verified BCrypt hash for 'password123'
UPDATE users
SET password_hash = '$2a$10$CsJK2qdPhdLumZISawvknerVObDUY.rvoRFYGpYbibfyas8IRrMXO'
WHERE id BETWEEN 1 AND 20;
