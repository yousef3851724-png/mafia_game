-- Create the legacy-compatible base table on fresh databases.
-- On existing databases this is a no-op and preserves every current row.
CREATE TABLE IF NOT EXISTS players (
  id TEXT PRIMARY KEY,
  coins INTEGER NOT NULL DEFAULT 0,
  diamonds INTEGER NOT NULL DEFAULT 0,
  token TEXT,
  role TEXT NOT NULL DEFAULT 'player'
);

-- Add Worker authentication/profile fields without replacing player identities.
ALTER TABLE players ADD COLUMN username TEXT;
ALTER TABLE players ADD COLUMN username_normalized TEXT;
ALTER TABLE players ADD COLUMN password_hash TEXT;
ALTER TABLE players ADD COLUMN salt TEXT;
ALTER TABLE players ADD COLUMN created_at INTEGER;
ALTER TABLE players ADD COLUMN is_admin INTEGER NOT NULL DEFAULT 0;

CREATE UNIQUE INDEX IF NOT EXISTS idx_players_username_normalized
  ON players(username_normalized)
  WHERE username_normalized IS NOT NULL;
