-- DUMMY FOR ASM LAB - NO REAL DATA
-- This is not a real database dump.

CREATE TABLE users (
  id INT PRIMARY KEY,
  email VARCHAR(255),
  password_hash VARCHAR(255)
);

INSERT INTO users (id, email, password_hash) VALUES
  (1, 'alice@asm-lab.invalid', '$2y$10$DUMMYHASHDUMMYHASHDUMMYHASHDUMMYHASHDUMMYHA'),
  (2, 'bob@asm-lab.invalid',   '$2y$10$DUMMYHASHDUMMYHASHDUMMYHASHDUMMYHASHDUMMYHA');

-- end of dummy dump
