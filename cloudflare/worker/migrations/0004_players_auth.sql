-- Add Worker authentication fields to the existing player identity table.
-- Existing player IDs, balances, tokens, roles, items, and purchase history are preserved.
ALTER TABLE players ADD COLUMN username TEXT;
ALTER TABLE players ADD COLUMN username_normalized TEXT;
ALTER TABLE players ADD COLUMN password_hash TEXT;
ALTER TABLE players ADD COLUMN salt TEXT;
ALTER TABLE players ADD COLUMN created_at INTEGER;
ALTER TABLE players ADD COLUMN is_admin INTEGER NOT NULL DEFAULT 0;

CREATE UNIQUE INDEX IF NOT EXISTS idx_players_username_normalized
  ON players(username_normalized)
  WHERE username_normalized IS NOT NULL;
