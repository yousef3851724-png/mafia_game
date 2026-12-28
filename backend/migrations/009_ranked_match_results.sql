ALTER TABLE players
  ADD COLUMN IF NOT EXISTS ranked_points INTEGER NOT NULL DEFAULT 1000 CHECK (ranked_points >= 0),
  ADD COLUMN IF NOT EXISTS ranked_games BIGINT NOT NULL DEFAULT 0 CHECK (ranked_games >= 0),
  ADD COLUMN IF NOT EXISTS ranked_wins BIGINT NOT NULL DEFAULT 0 CHECK (ranked_wins >= 0);

CREATE TABLE IF NOT EXISTS ranked_match_results (
  room_id UUID NOT NULL REFERENCES game_rooms(id) ON DELETE CASCADE,
  player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
  scenario_id VARCHAR(64) NOT NULL,
  winner VARCHAR(16) NOT NULL CHECK (winner IN ('mafia', 'town')),
  player_team VARCHAR(16) NOT NULL CHECK (player_team IN ('mafia', 'town')),
  points_delta INTEGER NOT NULL,
  points_after INTEGER NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (room_id, player_id)
);

CREATE INDEX IF NOT EXISTS idx_players_ranked_leaderboard
  ON players(ranked_points DESC, ranked_wins DESC, ranked_games ASC);
CREATE INDEX IF NOT EXISTS idx_ranked_results_player_created
  ON ranked_match_results(player_id, created_at DESC);
