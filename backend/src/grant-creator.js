'use strict';

require('dotenv').config();
const { loadConfig } = require('./config');
const { createDatabase } = require('./db');

async function main() {
  const username = (process.env.CREATOR_USERNAME || '').trim().toLocaleLowerCase();
  if (!username) return;
  const pool = createDatabase(loadConfig());
  try {
    const found = await pool.query('SELECT id FROM players WHERE username_normalized = $1', [username]);
    if (!found.rowCount) return console.warn('CREATOR_USERNAME: player not found');
    const id = found.rows[0].id;
    await pool.query(
      `INSERT INTO moderation_role_assignments(player_id, role)
       SELECT $1::uuid, 'creator' WHERE NOT EXISTS (
         SELECT 1 FROM moderation_role_assignments WHERE role = 'creator' AND revoked_at IS NULL)`,
      [id]
    );
    await pool.query(
      `INSERT INTO player_global_roles(player_id, role) VALUES ($1, 'platform_creator')
       ON CONFLICT DO NOTHING`,
      [id]
    );
    console.log('Creator role checked');
  } finally {
    await pool.end();
  }
}

main().catch(error => console.error('Creator grant failed:', error.message));
