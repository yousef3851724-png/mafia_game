ALTER TABLE players
  ADD COLUMN IF NOT EXISTS rating INTEGER NOT NULL DEFAULT 0 CHECK (rating >= 0),
  ADD COLUMN IF NOT EXISTS ranked_games_played BIGINT NOT NULL DEFAULT 0 CHECK (ranked_games_played >= 0),
  ADD COLUMN IF NOT EXISTS ranked_games_won BIGINT NOT NULL DEFAULT 0 CHECK (ranked_games_won >= 0);

CREATE TABLE IF NOT EXISTS ranked_game_results (
  room_id UUID NOT NULL REFERENCES game_rooms(id) ON DELETE CASCADE,
  player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
  role VARCHAR(24) NOT NULL,
  won BOOLEAN NOT NULL,
  rating_delta INTEGER NOT NULL,
  rating_after INTEGER NOT NULL CHECK (rating_after >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (room_id, player_id)
);

CREATE INDEX IF NOT EXISTS idx_players_ranked_rating
  ON players(rating DESC, ranked_games_won DESC)
  WHERE ranked_games_played > 0;
