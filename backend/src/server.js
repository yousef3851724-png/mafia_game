'use strict';

require('dotenv').config();
const crypto = require('node:crypto');
const http = require('node:http');
const express = require('express');
const helmet = require('helmet');
const cors = require('cors');
const rateLimit = require('express-rate-limit');
const { z } = require('zod');
const { WebSocketServer, WebSocket } = require('ws');
const { loadConfig } = require('./config');
const { createDatabase, withTransaction } = require('./db');
const { signAccessToken, verifyAccessToken, requireAuth } = require('./security');
const { assignRoles } = require('./game-rules');
const { SCENARIOS, validateRoomScenario } = require('./scenario-catalog');
const { rankedPointsDelta } = require('./ranked-scoring');
const { startGameState, applyGameAction, advanceExpiredPhase } = require('./game-session');
const { createModerationRouter } = require('./moderation');
const { createPaymentsRouter } = require('./payments');
const { INITIAL_PLAYER_WALLET } = require('./wallet');
const { normalizePhone, hashCode, generateCode } = require('./phone-auth');
const { sendOtpSms } = require('./sms');
const OpenAI = require('openai');

const config = loadConfig();
const pool = createDatabase(config);
const app = express();
app.disable('x-powered-by');
if (config.TRUST_PROXY > 0) app.set('trust proxy', config.TRUST_PROXY);
app.use(helmet());
app.use(cors({
  origin(origin, callback) {
    if (!origin || config.CORS_ORIGINS.length === 0 || config.CORS_ORIGINS.includes(origin)) return callback(null, true);
    return callback(new Error('Origin not allowed'));
  }
}));
app.use(express.json({ limit: '32kb', strict: true }));
app.use(rateLimit({ windowMs: 60_000, limit: 120, standardHeaders: 'draft-8', legacyHeaders: false }));

const authLimiter = rateLimit({ windowMs: 15 * 60_000, limit: 10, standardHeaders: 'draft-8', legacyHeaders: false });
const auth = requireAuth(config, pool);
const openai = config.OPENAI_API_KEY ? new OpenAI({ apiKey: config.OPENAI_API_KEY }) : null;
const aiLimiter = rateLimit({ windowMs: 60_000, limit: 10, standardHeaders: 'draft-8', legacyHeaders: false });
app.use('/api/v1/moderation', createModerationRouter({ pool, auth }));
app.use('/api/v1/payments', createPaymentsRouter({ pool, auth, config }));
const usernameSchema = z.string().trim().min(3).max(24).regex(/^[\p{L}\p{N}_-]+$/u);
const passwordSchema = z.string().min(10).max(128);
const roomCodeSchema = z.string().trim().toUpperCase().regex(/^[A-Z2-9]{6}$/);

function fail(res, status, code, message) {
  return res.status(status).json({ error: { code, message } });
}
function publicPlayer(row) {
  return {
    id: row.id, username: row.username, referralCode: row.referral_code,
    level: row.level, xp: row.xp, coins: row.coins, diamonds: row.diamonds,
    gamesPlayed: row.games_played, gamesWon: row.games_won,
    avatarId: row.avatar_id, frameId: row.frame_id, isGuest: row.is_guest === true,
    phone: row.phone || null
  };
}
async function getPlayer(playerId) {
  const result = await pool.query(
    'SELECT id, username, referral_code, level, xp, coins, diamonds, games_played, games_won, avatar_id, frame_id, is_guest, phone FROM players WHERE id = $1',
    [playerId]
  );
  return result.rows[0] || null;
}
async function appendEvent(client, roomId, actorId, eventType, payload = {}) {
  await client.query(
    'INSERT INTO game_events(room_id, actor_id, event_type, payload) VALUES ($1, $2, $3, $4::jsonb)',
    [roomId, actorId || null, eventType, JSON.stringify(payload)]
  );
}

async function recordRankedMatch(client, roomId, state) {
  if (!state?.winner || !['mafia', 'town'].includes(state.winner) || state.mode !== 'ranked') return;
  for (const entry of (Array.isArray(state.roles) ? state.roles : [])) {
    if (!entry || typeof entry.playerId !== 'string') continue;
    if (!['mafia', 'town', 'doctor', 'detective', 'citizen'].includes(entry.role)) continue;
    const playerTeam = entry.role === 'mafia' ? 'mafia' : 'town';
    const won = playerTeam === state.winner;
    const delta = rankedPointsDelta(entry.role, state.winner);
    const existing = await client.query(
      'SELECT 1 FROM ranked_match_results WHERE room_id = $1 AND player_id = $2',
      [roomId, entry.playerId]
    );
    if (existing.rowCount) continue;
    const updated = await client.query(
      `UPDATE players SET ranked_points = GREATEST(0, ranked_points + $2),
       ranked_games = ranked_games + 1,
       ranked_wins = ranked_wins + CASE WHEN $3 THEN 1 ELSE 0 END,
       updated_at = NOW() WHERE id = $1 RETURNING ranked_points`,
      [entry.playerId, delta, won]
    );
    if (!updated.rowCount) continue;
    await client.query(
      `INSERT INTO ranked_match_results(room_id, player_id, scenario_id, winner, player_team, points_delta, points_after)
       VALUES ($1,$2,$3,$4,$5,$6,$7)`,
      [roomId, entry.playerId, state.scenarioId || 'classic', state.winner, playerTeam, delta, updated.rows[0].ranked_points]
    );
  }
}


app.post('/api/v1/ai/assistant', auth, aiLimiter, async (req, res) => {
  if (req.auth.isGuest) return fail(res, 403, 'GUEST_FEATURE_RESTRICTED', 'دستیار هوش مصنوعی برای حساب مهمان فعال نیست.');
  if (!openai) {
    return fail(res, 503, 'AI_NOT_CONFIGURED', 'سرویس هوش مصنوعی هنوز در سرور پیکربندی نشده است.');
  }

  const input = z.object({
    message: z.string().trim().min(1).max(2000),
    language: z.enum(['fa', 'en']).optional().default('fa')
  }).safeParse(req.body);

  if (!input.success) {
    return fail(res, 400, 'VALIDATION_ERROR', 'پیام معتبر نیست یا از حد مجاز طولانی‌تر است.');
  }

  try {
    const response = await openai.responses.create({
      model: config.OPENAI_MODEL,
      instructions: input.data.language === 'fa'
        ? 'تو دستیار رسمی بازی Mafia Radical هستی. به فارسی پاسخ بده. قوانین بازی را روشن توضیح بده، راهبردهای منصفانه پیشنهاد کن و ادعای دسترسی به اطلاعات پنهان یا وضعیت زنده بازی نکن مگر اینکه در ورودی ارائه شده باشد. کوتاه و مفید پاسخ بده.'
        : 'You are the official Mafia Radical game assistant. Explain game rules clearly, offer fair strategy, and do not claim access to hidden information or live game state unless it is provided. Be concise and helpful.',
      input: input.data.message,
      max_output_tokens: 500
    });

    const answer = typeof response.output_text === 'string' ? response.output_text.trim() : '';
    if (!answer) {
      return fail(res, 502, 'AI_EMPTY_RESPONSE', 'پاسخ هوش مصنوعی دریافت نشد؛ دوباره تلاش کنید.');
    }
    return res.json({ answer, model: config.OPENAI_MODEL });
  } catch (error) {
    // Do not log request contents, credentials, or raw provider errors.
    console.error('OpenAI request failed:', error?.status || error?.name || 'unknown_error');
    return fail(res, 502, 'AI_PROVIDER_ERROR', 'ارتباط با سرویس هوش مصنوعی برقرار نشد؛ بعداً دوباره تلاش کنید.');
  }
});

app.get('/health', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ service: 'Mafia Radical API', status: 'ok', database: 'ok', websocket: '/lobby' });
  } catch (_) {
    res.status(503).json({ service: 'Mafia Radical API', status: 'degraded', database: 'unavailable' });
  }
});

// ---- Phone OTP Auth ----
const otpLimiter = rateLimit({ windowMs: 15 * 60_000, limit: 30, standardHeaders: 'draft-8', legacyHeaders: false });

app.post('/api/v1/auth/request-otp', otpLimiter, async (req, res, next) => {
  try {
    const phone = normalizePhone(req.body && req.body.phone);
    if (!phone) return fail(res, 400, 'INVALID_PHONE', 'شماره موبایل معتبر نیست.');

    const recent = await pool.query(
      `SELECT 1 FROM otp_codes
        WHERE phone = $1 AND created_at > NOW() - ($2 || ' seconds')::interval
        LIMIT 1`,
      [phone, String(config.OTP_RESEND_SECONDS)]
    );
    if (recent.rowCount > 0) {
      return fail(res, 429, 'RATE_LIMITED', 'کمی صبر کنید و دوباره امتحان کنید.');
    }

    const code = generateCode();
    const hash = hashCode(config.OTP_SECRET, code);

    await pool.query(
      `INSERT INTO otp_codes (phone, code_hash, expires_at)
       VALUES ($1, $2, NOW() + ($3 || ' seconds')::interval)`,
      [phone, hash, String(config.OTP_TTL_SECONDS)]
    );

    await sendOtpSms(phone, code);

    await pool.query(
      `INSERT INTO auth_audit (phone, action, ip) VALUES ($1, 'request_otp', $2)`,
      [phone, req.ip || null]
    );

    return res.json({ ok: true, ttl: config.OTP_TTL_SECONDS });
  } catch (error) { next(error); }
});

app.post('/api/v1/auth/verify-otp', otpLimiter, async (req, res, next) => {
  try {
    const phone = normalizePhone(req.body && req.body.phone);
    const code = String((req.body && req.body.code) || '').trim();
    if (!phone || !/^[0-9]{6}$/.test(code)) {
      return fail(res, 400, 'INVALID_INPUT', 'شماره یا کد معتبر نیست.');
    }

    const rowResult = await pool.query(
      `SELECT id, code_hash, attempts
         FROM otp_codes
        WHERE phone = $1 AND consumed_at IS NULL AND expires_at > NOW()
        ORDER BY created_at DESC LIMIT 1`,
      [phone]
    );
    const row = rowResult.rows[0];
    if (!row) return fail(res, 400, 'CODE_EXPIRED', 'کد منقضی شده، دوباره دریافت کنید.');

    if (row.attempts >= config.OTP_MAX_ATTEMPTS) {
      await pool.query(`UPDATE otp_codes SET consumed_at = NOW() WHERE id = $1`, [row.id]);
      return fail(res, 429, 'TOO_MANY_ATTEMPTS', 'تلاش‌های زیاد؛ کد جدید بگیرید.');
    }

    const ok = hashCode(config.OTP_SECRET, code) === row.code_hash;
    await pool.query(`UPDATE otp_codes SET attempts = attempts + 1 WHERE id = $1`, [row.id]);

    if (!ok) {
      await pool.query(
        `INSERT INTO auth_audit (phone, action) VALUES ($1, 'verify_fail')`,
        [phone]
      );
      return fail(res, 401, 'INVALID_CODE', 'کد وارد شده اشتباه است.');
    }

    await pool.query(`UPDATE otp_codes SET consumed_at = NOW() WHERE id = $1`, [row.id]);

    let playerRow = (await pool.query(
      `SELECT id, username, referral_code, level, xp, coins, diamonds,
              games_played, games_won, avatar_id, frame_id, is_guest, phone
         FROM players WHERE phone = $1`,
      [phone]
    )).rows[0];

    if (!playerRow) {
      const id = crypto.randomUUID();
      const username = 'p_' + phone;
      const referralCode = 'P-' + crypto.randomBytes(5).toString('hex').toUpperCase();
      const inserted = await pool.query(
        `INSERT INTO players(id, username, username_normalized, password_hash, referral_code,
                             coins, diamonds, is_guest, phone)
         VALUES ($1, $2, $3, NULL, $4, $5, $6, FALSE, $7)
         RETURNING id, username, referral_code, level, xp, coins, diamonds,
                   games_played, games_won, avatar_id, frame_id, is_guest, phone`,
        [id, username, username, referralCode,
         INITIAL_PLAYER_WALLET.coins, INITIAL_PLAYER_WALLET.diamonds, phone]
      );
      playerRow = inserted.rows[0];
    }

    await pool.query(
      `INSERT INTO auth_audit (phone, action) VALUES ($1, 'verify_ok')`,
      [phone]
    );

    return res.json({
      token: signAccessToken(playerRow, config),
      player: publicPlayer(playerRow)
    });
  } catch (error) { next(error); }
});

// ---- Old auth routes: deprecated ----
app.post('/api/v1/auth/register', (_req, res) =>
  fail(res, 410, 'DEPRECATED_USE_PHONE_OTP', 'از ورود با شماره موبایل استفاده کنید.'));
app.post('/api/v1/auth/login', (_req, res) =>
  fail(res, 410, 'DEPRECATED_USE_PHONE_OTP', 'از ورود با شماره موبایل استفاده کنید.'));


app.get('/api/v1/me', auth, async (req, res, next) => {
  try {
    const player = await getPlayer(req.auth.sub);
    if (!player) return fail(res, 401, 'ACCOUNT_NOT_FOUND', 'حساب کاربری پیدا نشد.');
    return res.json({ player: publicPlayer(player) });
  } catch (error) { next(error); }
});

app.get('/api/v1/leaderboard', auth, async (req, res, next) => {
  try {
    const input = z.object({ limit: z.coerce.number().int().min(1).max(100).default(50) }).safeParse(req.query);
    if (!input.success) return fail(res, 400, 'VALIDATION_ERROR', 'تعداد ردیف‌های جدول معتبر نیست.');
    const result = await pool.query(
      `SELECT id, username, level, ranked_points, ranked_games, ranked_wins,
       CASE WHEN ranked_games = 0 THEN 0 ELSE ROUND(ranked_wins::numeric * 100 / ranked_games)::int END AS win_rate
       FROM players WHERE is_guest = FALSE
       ORDER BY ranked_points DESC, ranked_wins DESC, ranked_games ASC, created_at ASC LIMIT $1`,
      [input.data.limit]
    );
    const mine = await pool.query('SELECT ranked_points, ranked_games, ranked_wins FROM players WHERE id = $1', [req.auth.sub]);
    res.json({
      leaderboard: result.rows.map((row, index) => ({
        rank: index + 1, playerId: row.id, username: row.username, level: row.level,
        points: row.ranked_points, games: row.ranked_games, wins: row.ranked_wins, winRate: row.win_rate
      })),
      me: mine.rows[0] || null
    });
  } catch (error) { next(error); }
});

app.get('/api/v1/scenarios', auth, (_req, res) => {
  res.json({ scenarios: Object.entries(SCENARIOS).map(([id, item]) => ({ id, title: item.title, minPlayers: item.minPlayers, maxPlayers: item.maxPlayers, modes: item.modes, availableOnline: item.engine === 'classic' })) });
});

app.get('/api/v1/rooms', auth, async (_req, res, next) => {
  try {
    const result = await pool.query(
      `SELECT r.id, r.code, r.status, r.max_players, r.settings, r.created_at,
              p.username AS owner_name, COUNT(rp.player_id)::int AS player_count
       FROM game_rooms r JOIN players p ON p.id = r.owner_id
       LEFT JOIN room_players rp ON rp.room_id = r.id
       WHERE r.status = 'waiting'
       GROUP BY r.id, p.username ORDER BY r.created_at DESC LIMIT 50`
    );
    res.json({ rooms: result.rows.map(row => ({
      id: row.id, code: row.code, status: row.status, maxPlayers: row.max_players,
      playerCount: row.player_count, ownerName: row.owner_name,
      scenarioId: row.settings?.scenarioId || 'classic', scenarioTitle: SCENARIOS[row.settings?.scenarioId || 'classic']?.title || 'کلاسیک', mode: row.settings?.mode || 'friendly', createdAt: row.created_at
    })) });
  } catch (error) { next(error); }
});

app.post('/api/v1/rooms', auth, async (req, res, next) => {
  try {
    const input = z.object({ scenarioId: z.string().trim().min(1).max(64).default('classic'), mode: z.enum(['friendly', 'ranked']).default('friendly'), maxPlayers: z.number().int().min(4).max(20).default(20) }).safeParse(req.body || {});
    if (!input.success) return fail(res, 400, 'VALIDATION_ERROR', 'تنظیمات اتاق معتبر نیست.');
    if (input.data.mode === 'ranked' && req.auth.isGuest) return fail(res, 403, 'RANKED_ACCOUNT_REQUIRED', 'برای بازی امتیازی باید با حساب کاربری ثبت‌شده وارد شوید.');
    const scenarioCheck = validateRoomScenario(input.data);
    if (!scenarioCheck.ok) return fail(res, 400, scenarioCheck.code, 'سناریو یا ظرفیت انتخاب‌شده معتبر نیست یا هنوز برای بازی آنلاین آماده نشده است.');
    const roomId = crypto.randomUUID();
    const code = crypto.randomBytes(4).toString('hex').toUpperCase().replace(/[01IO]/g, '2').slice(0, 6);
    const result = await withTransaction(pool, async client => {
      const room = await client.query(
        `INSERT INTO game_rooms(id, code, owner_id, max_players, settings)
         VALUES ($1, $2, $3, $4, $5::jsonb) RETURNING id, code, status, max_players, settings`,
        [roomId, code, req.auth.sub, input.data.maxPlayers, JSON.stringify({ scenarioId: input.data.scenarioId, mode: input.data.mode })]
      );
      await client.query('INSERT INTO room_players(room_id, player_id, seat) VALUES ($1, $2, 1)', [roomId, req.auth.sub]);
      await appendEvent(client, roomId, req.auth.sub, 'room_created', { maxPlayers: input.data.maxPlayers, scenarioId: input.data.scenarioId, mode: input.data.mode });
      return room.rows[0];
    });
    res.status(201).json({ room: { id: result.id, code: result.code, status: result.status, maxPlayers: result.max_players, scenarioId: input.data.scenarioId, mode: input.data.mode } });
  } catch (error) { next(error); }
});

app.post('/api/v1/rooms/join', auth, async (req, res, next) => {
  try {
    const input = z.object({ code: roomCodeSchema }).safeParse(req.body);
    if (!input.success) return fail(res, 400, 'VALIDATION_ERROR', 'کد اتاق معتبر نیست.');
    const result = await withTransaction(pool, async client => {
      const found = await client.query('SELECT * FROM game_rooms WHERE code = $1 FOR UPDATE', [input.data.code]);
      const room = found.rows[0];
      if (!room || room.status !== 'waiting') return { error: 'ROOM_UNAVAILABLE' };
      if (room.settings?.mode === 'ranked' && req.auth.isGuest) return { error: 'RANKED_ACCOUNT_REQUIRED' };
      const existing = await client.query('SELECT 1 FROM room_players WHERE room_id = $1 AND player_id = $2', [room.id, req.auth.sub]);
      if (existing.rowCount) return { roomId: room.id, code: room.code };
      const count = await client.query('SELECT COUNT(*)::int AS count FROM room_players WHERE room_id = $1', [room.id]);
      if (count.rows[0].count >= room.max_players) return { error: 'ROOM_FULL' };
      const seats = await client.query('SELECT seat FROM room_players WHERE room_id = $1 AND seat IS NOT NULL', [room.id]);
      const occupied = new Set(seats.rows.map(row => row.seat));
      let seat = 1;
      while (occupied.has(seat)) seat++;
      await client.query('INSERT INTO room_players(room_id, player_id, seat) VALUES ($1, $2, $3)', [room.id, req.auth.sub, seat]);
      await appendEvent(client, room.id, req.auth.sub, 'player_joined', {});
      return { roomId: room.id, code: room.code };
    });
    if (result.error === 'ROOM_UNAVAILABLE') return fail(res, 404, result.error, 'اتاق پیدا نشد یا دیگر پذیرای بازیکن نیست.');
    if (result.error === 'ROOM_FULL') return fail(res, 409, result.error, 'ظرفیت اتاق تکمیل است.');
    if (result.error === 'RANKED_ACCOUNT_REQUIRED') return fail(res, 403, result.error, 'برای ورود به اتاق امتیازی باید حساب کاربری ثبت‌شده داشته باشید.');
    return res.json({ room: result });
  } catch (error) { next(error); }
});

app.post('/api/v1/rooms/:code/ready', auth, async (req, res, next) => {
  try {
    const code = roomCodeSchema.safeParse(req.params.code);
    const ready = z.boolean().safeParse(req.body?.ready);
    if (!code.success || !ready.success) return fail(res, 400, 'VALIDATION_ERROR', 'درخواست آماده‌بودن معتبر نیست.');
    const result = await withTransaction(pool, async client => {
      const roomResult = await client.query('SELECT id, status FROM game_rooms WHERE code = $1 FOR UPDATE', [code.data]);
      const room = roomResult.rows[0];
      if (!room || room.status !== 'waiting') return { error: 'ROOM_UNAVAILABLE' };
      const update = await client.query(
        'UPDATE room_players SET is_ready = $3 WHERE room_id = $1 AND player_id = $2',
        [room.id, req.auth.sub, ready.data]
      );
      if (!update.rowCount) return { error: 'NOT_IN_ROOM' };
      await appendEvent(client, room.id, req.auth.sub, 'player_ready', { ready: ready.data });
      return { roomId: room.id, ready: ready.data };
    });
    if (result.error === 'ROOM_UNAVAILABLE') return fail(res, 404, result.error, 'اتاق در دسترس نیست.');
    if (result.error === 'NOT_IN_ROOM') return fail(res, 403, result.error, 'عضو این اتاق نیستید.');
    res.json(result);
  } catch (error) { next(error); }
});

app.post('/api/v1/rooms/:code/start', auth, async (req, res, next) => {
  try {
    const code = roomCodeSchema.safeParse(req.params.code);
    if (!code.success) return fail(res, 400, 'VALIDATION_ERROR', 'کد اتاق معتبر نیست.');
    const result = await withTransaction(pool, async client => {
      const roomResult = await client.query('SELECT * FROM game_rooms WHERE code = $1 FOR UPDATE', [code.data]);
      const room = roomResult.rows[0];
      if (!room || room.status !== 'waiting') return { error: 'ROOM_UNAVAILABLE' };
      if (room.owner_id !== req.auth.sub) return { error: 'OWNER_ONLY' };
      const settings = room.settings || {};
      const scenarioCheck = validateRoomScenario({ scenarioId: settings.scenarioId || 'classic', mode: settings.mode || 'friendly', maxPlayers: room.max_players });
      if (!scenarioCheck.ok || scenarioCheck.scenario.engine !== 'classic') return { error: 'SCENARIO_ENGINE_NOT_READY' };
      const members = await client.query(
        'SELECT rp.player_id, rp.is_ready FROM room_players rp WHERE rp.room_id = $1 ORDER BY rp.seat',
        [room.id]
      );
      if (members.rowCount < scenarioCheck.scenario.minPlayers) return { error: 'NOT_ENOUGH_PLAYERS' };
      if (members.rowCount > room.max_players || members.rowCount > scenarioCheck.scenario.maxPlayers) return { error: 'INVALID_PLAYER_COUNT' };
      if (members.rows.some(member => !member.is_ready && member.player_id !== req.auth.sub)) return { error: 'PLAYERS_NOT_READY' };
      const roleMap = assignRoles(members.rows.map(row => row.player_id), max => crypto.randomInt(0, max));
      const state = { ...startGameState(roleMap, members.rows.map(row => row.player_id)), scenarioId: settings.scenarioId || 'classic', mode: settings.mode || 'friendly' };
      await client.query(
        "UPDATE game_rooms SET status = 'in_game', game_state = $2::jsonb, version = version + 1, updated_at = NOW() WHERE id = $1",
        [room.id, JSON.stringify(state)]
      );
      await appendEvent(client, room.id, req.auth.sub, 'game_started', { playerCount: members.rowCount, round: 1 });
      return { roomId: room.id, code: room.code, state };
    });
    if (result.error === 'ROOM_UNAVAILABLE') return fail(res, 404, result.error, 'اتاق در دسترس نیست.');
    if (result.error === 'OWNER_ONLY') return fail(res, 403, result.error, 'فقط سازنده اتاق می‌تواند بازی را آغاز کند.');
    if (result.error === 'NOT_ENOUGH_PLAYERS') return fail(res, 409, result.error, 'تعداد بازیکنان برای این سناریو کافی نیست.');
    if (result.error === 'INVALID_PLAYER_COUNT') return fail(res, 409, result.error, 'تعداد بازیکنان با ظرفیت این سناریو هماهنگ نیست.');
    if (result.error === 'SCENARIO_ENGINE_NOT_READY') return fail(res, 409, result.error, 'موتور آنلاین این سناریو هنوز تکمیل نشده است.');
    if (result.error === 'PLAYERS_NOT_READY') return fail(res, 409, result.error, 'همه بازیکنان باید آماده باشند.');
    // Push a private, per-player initial state to every connected client.
    await broadcastGameState(result.roomId);
    res.json({ room: { id: result.roomId, code: result.code, status: 'in_game' }, message: 'بازی آغاز شد.' });
  } catch (error) { next(error); }
});

app.get('/api/v1/rooms/:code/state', auth, async (req, res, next) => {
  try {
    const code = roomCodeSchema.safeParse(req.params.code);
    if (!code.success) return fail(res, 400, 'VALIDATION_ERROR', 'کد اتاق معتبر نیست.');
    const roomResult = await pool.query('SELECT id, status, settings, game_state, version FROM game_rooms WHERE code = $1', [code.data]);
    const room = roomResult.rows[0];
    if (!room) return fail(res, 404, 'ROOM_NOT_FOUND', 'اتاق پیدا نشد.');
    const member = await pool.query('SELECT 1 FROM room_players WHERE room_id = $1 AND player_id = $2', [room.id, req.auth.sub]);
    if (!member.rowCount) return fail(res, 403, 'NOT_IN_ROOM', 'عضو این اتاق نیستید.');
    const state = room.game_state || {};
    const ownRole = Array.isArray(state.roles) ? state.roles.find(item => item.playerId === req.auth.sub)?.role : null;
    res.json({
      room: { code: code.data, status: room.status, version: room.version, scenarioId: room.settings?.scenarioId || 'classic', mode: room.settings?.mode || 'friendly' },
      game: room.status === 'in_game' || room.status === 'finished' ? {
        phase: state.phase, round: state.round, scenarioId: state.scenarioId || room.settings?.scenarioId || 'classic', mode: state.mode || room.settings?.mode || 'friendly', alivePlayerIds: state.alivePlayerIds,
        ownRole, winner: state.winner || null
      } : null
    });
  } catch (error) { next(error); }
});

const server = http.createServer(app);
const wss = new WebSocketServer({ noServer: true, maxPayload: 16 * 1024 });
const socketsByRoom = new Map();

function send(ws, data) {
  if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(data));
}
function broadcast(roomId, data) {
  const sockets = socketsByRoom.get(roomId);
  if (!sockets) return;
  for (const ws of sockets) send(ws, data);
}

async function sendGameState(ws) {
  const result = await pool.query(
    `SELECT r.code, r.status, r.game_state, r.version,
            p.username, rp.seat
     FROM game_rooms r
     JOIN room_players rp ON rp.room_id = r.id
     JOIN players p ON p.id = rp.player_id
     WHERE r.id = $1 AND rp.player_id = $2`,
    [ws.roomId, ws.playerId]
  );
  const room = result.rows[0];
  if (!room || !['in_game', 'finished'].includes(room.status) || !room.game_state) return;
  const state = room.game_state;
  const playersResult = await pool.query(
    `SELECT p.id, p.username AS name, rp.seat,
            (r.owner_id = p.id) AS "isHost",
            (p.id = ANY($2::uuid[])) AS alive
     FROM room_players rp
     JOIN players p ON p.id = rp.player_id
     JOIN game_rooms r ON r.id = rp.room_id
     WHERE rp.room_id = $1 ORDER BY rp.seat`,
    [ws.roomId, state.alivePlayerIds || []]
  );
  const ownRole = Array.isArray(state.roles)
    ? state.roles.find(item => item.playerId === ws.playerId)?.role || null
    : null;
  send(ws, {
    type: 'game_state',
    scenarioId: state.scenarioId || 'classic',
    phase: state.phase,
    round: state.round,
    seconds: state.phaseEndsAt ? Math.max(0, Math.ceil((new Date(state.phaseEndsAt).getTime() - Date.now()) / 1000)) : 0,
    players: playersResult.rows,
    myRole: ownRole,
    winner: state.winner || null,
    message: state.lastEvent || null,
    version: room.version
  });
}

async function broadcastGameState(roomId) {
  const sockets = socketsByRoom.get(roomId);
  if (!sockets) return;
  await Promise.all([...sockets].map(ws => sendGameState(ws).catch(() => {
    send(ws, { type: 'error', code: 'GAME_STATE_UNAVAILABLE' });
  })));
}
async function lobbySnapshot(roomId) {
  const result = await pool.query(
    `SELECT p.id, p.username, rp.seat, rp.is_ready, (r.owner_id = p.id) AS is_host
     FROM room_players rp JOIN players p ON p.id = rp.player_id
     JOIN game_rooms r ON r.id = rp.room_id
     WHERE rp.room_id = $1 ORDER BY rp.seat`,
    [roomId]
  );
  return result.rows.map(row => ({
    id: row.id, name: row.username, username: row.username,
    seat: row.seat, ready: row.is_ready, isHost: row.is_host
  }));
}

const phaseTicker = setInterval(async () => {
  try {
    const activeRooms = await pool.query("SELECT id FROM game_rooms WHERE status = 'in_game'");
    for (const item of activeRooms.rows) {
      const result = await withTransaction(pool, async client => {
        const roomResult = await client.query('SELECT status, game_state FROM game_rooms WHERE id = $1 FOR UPDATE', [item.id]);
        const room = roomResult.rows[0];
        if (!room || room.status !== 'in_game') return null;
        const advanced = advanceExpiredPhase(room.game_state || {});
        if (!advanced) return null;
        const status = advanced.state.winner ? 'finished' : 'in_game';
        await client.query(
          'UPDATE game_rooms SET status = $2, game_state = $3::jsonb, version = version + 1, updated_at = NOW() WHERE id = $1',
          [item.id, status, JSON.stringify(advanced.state)]
        );
        await appendEvent(client, item.id, null, 'phase_advanced', {
          phase: advanced.state.phase, round: advanced.state.round, winner: advanced.state.winner || null
        });
        if (advanced.state.winner) await recordRankedMatch(client, item.id, advanced.state);
        return advanced;
      });
      if (result) {
        for (const privateResult of result.privateResults || []) {
          for (const client of socketsByRoom.get(item.id) || []) {
            if (client.playerId === privateResult.playerId) send(client, { type: 'investigation_result', ...privateResult });
          }
        }
        await broadcastGameState(item.id);
      }
    }
  } catch (error) {
    console.error('Game phase ticker failed:', error.message);
  }
}, 1000);
phaseTicker.unref();

server.on('upgrade', async (request, socket, head) => {
  try {
    const url = new URL(request.url, 'http://localhost');
    if (url.pathname !== '/lobby') return socket.destroy();
    const token = url.searchParams.get('token');
    if (!token) return socket.destroy();
    const identity = verifyAccessToken(token, config);
    const activeBan = await pool.query(
      'SELECT 1 FROM player_bans WHERE player_id = $1 AND revoked_at IS NULL AND starts_at <= NOW() AND ends_at > NOW() LIMIT 1',
      [identity.sub]
    );
    if (activeBan.rowCount) return socket.destroy();
    const roomCode = roomCodeSchema.safeParse(url.searchParams.get('roomCode'));
    if (!roomCode.success) return socket.destroy();
    const roomResult = await pool.query('SELECT id, code, status FROM game_rooms WHERE code = $1', [roomCode.data]);
    const room = roomResult.rows[0];
    if (!room || room.status === 'closed') return socket.destroy();
    const member = await pool.query('SELECT 1 FROM room_players WHERE room_id = $1 AND player_id = $2', [room.id, identity.sub]);
    if (!member.rowCount) return socket.destroy();
    wss.handleUpgrade(request, socket, head, ws => {
      ws.playerId = identity.sub;
      ws.roomId = room.id;
      ws.roomCode = room.code;
      wss.emit('connection', ws);
    });
  } catch (_) { socket.destroy(); }
});

wss.on('connection', async ws => {
  if (!socketsByRoom.has(ws.roomId)) socketsByRoom.set(ws.roomId, new Set());
  socketsByRoom.get(ws.roomId).add(ws);
  try {
    const room = await pool.query('SELECT status FROM game_rooms WHERE id = $1', [ws.roomId]);
    if (room.rows[0]?.status === 'waiting') {
      send(ws, { type: 'players', players: await lobbySnapshot(ws.roomId) });
    } else {
      await sendGameState(ws);
    }
  } catch (_) { send(ws, { type: 'error', code: 'SERVER_ERROR' }); }
  ws.on('message', async raw => {
    let message;
    try { message = JSON.parse(raw.toString()); }
    catch (_) { return send(ws, { type: 'error', code: 'INVALID_JSON' }); }
    if (!message || typeof message.type !== 'string') return send(ws, { type: 'error', code: 'INVALID_MESSAGE' });
    try {
      if (message.type === 'ready') {
        if (typeof message.ready !== 'boolean') return send(ws, { type: 'error', code: 'VALIDATION_ERROR' });
        const result = await pool.query(
          "UPDATE room_players rp SET is_ready = $3 FROM game_rooms r WHERE rp.room_id = r.id AND r.id = $1 AND rp.player_id = $2 AND r.status = 'waiting'",
          [ws.roomId, ws.playerId, message.ready]
        );
        if (!result.rowCount) return send(ws, { type: 'error', code: 'ROOM_NOT_WAITING' });
        await pool.query('INSERT INTO game_events(room_id, actor_id, event_type, payload) VALUES ($1,$2,$3,$4::jsonb)',
          [ws.roomId, ws.playerId, 'player_ready', JSON.stringify({ ready: message.ready })]);
        broadcast(ws.roomId, { type: 'players', players: await lobbySnapshot(ws.roomId) });
      } else if (message.type === 'chat') {
        const text = typeof message.text === 'string' ? message.text.trim() : '';
        if (!text || text.length > 300) return send(ws, { type: 'error', code: 'INVALID_CHAT' });
        const player = await getPlayer(ws.playerId);
        const payload = { playerId: ws.playerId, username: player.username, text, sentAt: new Date().toISOString() };
        await pool.query('INSERT INTO game_events(room_id, actor_id, event_type, payload) VALUES ($1,$2,$3,$4::jsonb)',
          [ws.roomId, ws.playerId, 'chat', JSON.stringify(payload)]);
        broadcast(ws.roomId, { type: 'chat', ...payload });
      } else if (message.type === 'start') {
        const result = await withTransaction(pool, async client => {
          const roomResult = await client.query('SELECT * FROM game_rooms WHERE id = $1 FOR UPDATE', [ws.roomId]);
          const room = roomResult.rows[0];
          if (!room || room.status !== 'waiting') return { error: 'ROOM_UNAVAILABLE' };
          if (room.owner_id !== ws.playerId) return { error: 'OWNER_ONLY' };
          const settings = room.settings || {};
          const scenarioCheck = validateRoomScenario({ scenarioId: settings.scenarioId || 'classic', mode: settings.mode || 'friendly', maxPlayers: room.max_players });
          if (!scenarioCheck.ok || scenarioCheck.scenario.engine !== 'classic') return { error: 'SCENARIO_ENGINE_NOT_READY' };
          const members = await client.query(
            'SELECT player_id, is_ready FROM room_players WHERE room_id = $1 ORDER BY seat',
            [ws.roomId]
          );
          if (members.rowCount < scenarioCheck.scenario.minPlayers) return { error: 'NOT_ENOUGH_PLAYERS' };
          if (members.rowCount > room.max_players || members.rowCount > scenarioCheck.scenario.maxPlayers) return { error: 'INVALID_PLAYER_COUNT' };
          if (members.rows.some(item => !item.is_ready && item.player_id !== ws.playerId)) return { error: 'PLAYERS_NOT_READY' };
          const roleMap = assignRoles(members.rows.map(item => item.player_id), max => crypto.randomInt(0, max));
          const state = { ...startGameState(roleMap, members.rows.map(item => item.player_id)), scenarioId: settings.scenarioId || 'classic', mode: settings.mode || 'friendly' };
          await client.query(
            "UPDATE game_rooms SET status = 'in_game', game_state = $2::jsonb, version = version + 1, updated_at = NOW() WHERE id = $1",
            [ws.roomId, JSON.stringify(state)]
          );
          await appendEvent(client, ws.roomId, ws.playerId, 'game_started', { playerCount: members.rowCount });
          return { state };
        });
        if (result.error) return send(ws, { type: 'error', code: result.error });
        await broadcastGameState(ws.roomId);
      } else if (['vote', 'night_action', 'skip', 'begin_voting'].includes(message.type)) {
        const result = await withTransaction(pool, async client => {
          const roomResult = await client.query('SELECT status, owner_id, game_state FROM game_rooms WHERE id = $1 FOR UPDATE', [ws.roomId]);
          const room = roomResult.rows[0];
          if (!room || room.status !== 'in_game') return { error: 'GAME_NOT_ACTIVE' };
          const outcome = applyGameAction(room.game_state || {}, ws.playerId,
            { ...message, ownerId: room.owner_id });
          if (outcome.error) return outcome;
          const nextStatus = outcome.state.winner ? 'finished' : 'in_game';
          await client.query(
            'UPDATE game_rooms SET status = $2, game_state = $3::jsonb, version = version + 1, updated_at = NOW() WHERE id = $1',
            [ws.roomId, nextStatus, JSON.stringify(outcome.state)]
          );
          await appendEvent(client, ws.roomId, ws.playerId, message.type, {
            targetId: message.targetId || null,
            phase: outcome.state.phase,
            round: outcome.state.round
          });
          if (outcome.state.winner) await recordRankedMatch(client, ws.roomId, outcome.state);
          return outcome;
        });
        if (result.error) return send(ws, { type: 'error', code: result.error });
        for (const privateResult of result.privateResults || []) {
          for (const client of socketsByRoom.get(ws.roomId) || []) {
            if (client.playerId === privateResult.playerId) send(client, { type: 'investigation_result', ...privateResult });
          }
        }
        await broadcastGameState(ws.roomId);
      } else {
        send(ws, { type: 'error', code: 'UNSUPPORTED_OPERATION' });
      }
    } catch (error) {
      console.error('WebSocket message failed:', error.message);
      send(ws, { type: 'error', code: 'SERVER_ERROR' });
    }
  });
  ws.on('close', () => {
    const roomSockets = socketsByRoom.get(ws.roomId);
    if (roomSockets) {
      roomSockets.delete(ws);
      if (!roomSockets.size) socketsByRoom.delete(ws.roomId);
    }
  });
});


const groupNameSchema = z.string().trim().min(3).max(64);
const groupAcronymSchema = z.string().trim().toUpperCase().regex(/^[A-Z0-9]{2,8}$/);
const groupDescriptionSchema = z.string().trim().max(280).default('');
const groupVisibilitySchema = z.enum(['public', 'private', 'approval']);

async function getGlobalRoles(playerId) {
  const result = await pool.query('SELECT role FROM player_global_roles WHERE player_id = $1', [playerId]);
  return new Set(result.rows.map(row => row.role));
}
async function getGroupRole(groupId, playerId) {
  const result = await pool.query(
    "SELECT role, membership_status FROM player_group_members WHERE group_id = $1 AND player_id = $2",
    [groupId, playerId]
  );
  return result.rows[0] || null;
}
function publicGroup(row, membership = null) {
  return {
    id: row.id, name: row.name, acronym: row.acronym, description: row.description,
    visibility: row.visibility, officialVerified: row.official_verified === true,
    eagleBadge: row.official_verified === true,
    creatorId: row.creator_id, leaderId: row.leader_id,
    memberCount: Number(row.member_count || 0),
    myRole: membership?.membership_status === 'active' ? membership.role : null,
    membershipStatus: membership?.membership_status || null,
    createdAt: row.created_at
  };
}

app.get('/api/v1/groups', auth, async (req, res, next) => {
  try {
    const result = await pool.query(
      `SELECT g.*, COUNT(m.player_id) FILTER (WHERE m.membership_status = 'active')::int AS member_count,
              mine.role AS my_role, mine.membership_status AS my_status
       FROM player_groups g
       LEFT JOIN player_group_members m ON m.group_id = g.id
       LEFT JOIN player_group_members mine ON mine.group_id = g.id AND mine.player_id = $1
       WHERE g.visibility = 'public' OR mine.player_id IS NOT NULL
       GROUP BY g.id, mine.role, mine.membership_status
       ORDER BY g.official_verified DESC, g.created_at DESC LIMIT 100`,
      [req.auth.sub]
    );
    res.json({ groups: result.rows.map(row => publicGroup(row, row.my_status ? { role: row.my_role, membership_status: row.my_status } : null)) });
  } catch (error) { next(error); }
});

app.post('/api/v1/groups', auth, async (req, res, next) => {
  try {
    const input = z.object({
      name: groupNameSchema,
      acronym: groupAcronymSchema,
      description: groupDescriptionSchema,
      visibility: groupVisibilitySchema.default('public')
    }).safeParse(req.body || {});
    if (!input.success) return fail(res, 400, 'VALIDATION_ERROR', 'نام، مخفف یا تنظیمات گروه معتبر نیست.');
    const groupId = crypto.randomUUID();
    const result = await withTransaction(pool, async client => {
      const inserted = await client.query(
        `INSERT INTO player_groups(id, name, acronym, description, visibility, creator_id, leader_id)
         VALUES ($1,$2,$3,$4,$5,$6,$6)
         RETURNING *`,
        [groupId, input.data.name, input.data.acronym, input.data.description, input.data.visibility, req.auth.sub]
      );
      await client.query(
        "INSERT INTO player_group_members(group_id, player_id, role, membership_status) VALUES ($1,$2,'manager','active')",
        [groupId, req.auth.sub]
      );
      await client.query(
        "INSERT INTO player_group_audit(group_id, actor_id, target_id, action) VALUES ($1,$2,$2,'group_created')",
        [groupId, req.auth.sub]
      );
      return inserted.rows[0];
    });
    res.status(201).json({ group: publicGroup({ ...result, member_count: 1 }, { role: 'manager', membership_status: 'active' }) });
  } catch (error) {
    if (error.code === '23505') return fail(res, 409, 'ACRONYM_TAKEN', 'این مخفف قبلاً استفاده شده است.');
    next(error);
  }
});

app.get('/api/v1/groups/:groupId', auth, async (req, res, next) => {
  try {
    const groupId = z.string().uuid().safeParse(req.params.groupId);
    if (!groupId.success) return fail(res, 400, 'VALIDATION_ERROR', 'شناسه گروه معتبر نیست.');
    const result = await pool.query(
      `SELECT g.*, COUNT(m.player_id) FILTER (WHERE m.membership_status = 'active')::int AS member_count
       FROM player_groups g LEFT JOIN player_group_members m ON m.group_id = g.id
       WHERE g.id = $1 GROUP BY g.id`,
      [groupId.data]
    );
    const group = result.rows[0];
    if (!group) return fail(res, 404, 'GROUP_NOT_FOUND', 'گروه پیدا نشد.');
    const membership = await getGroupRole(group.id, req.auth.sub);
    if (group.visibility !== 'public' && !membership) return fail(res, 404, 'GROUP_NOT_FOUND', 'گروه پیدا نشد.');
    res.json({ group: publicGroup(group, membership) });
  } catch (error) { next(error); }
});

app.get('/api/v1/groups/:groupId/members', auth, async (req, res, next) => {
  try {
    const groupId = z.string().uuid().safeParse(req.params.groupId);
    if (!groupId.success) return fail(res, 400, 'VALIDATION_ERROR', 'شناسه گروه معتبر نیست.');
    const group = await pool.query('SELECT id, visibility FROM player_groups WHERE id = $1', [groupId.data]);
    if (!group.rowCount) return fail(res, 404, 'GROUP_NOT_FOUND', 'گروه پیدا نشد.');
    const membership = await getGroupRole(groupId.data, req.auth.sub);
    if (group.rows[0].visibility !== 'public' && !membership) return fail(res, 404, 'GROUP_NOT_FOUND', 'گروه پیدا نشد.');
    const members = await pool.query(
      `SELECT p.id, p.username, p.avatar_id, p.frame_id, m.role, m.joined_at
       FROM player_group_members m JOIN players p ON p.id = m.player_id
       WHERE m.group_id = $1 AND m.membership_status = 'active'
       ORDER BY CASE m.role WHEN 'manager' THEN 0 WHEN 'leader' THEN 1 ELSE 2 END, m.joined_at`,
      [groupId.data]
    );
    res.json({ members: members.rows.map(row => ({
      id: row.id, username: row.username, avatarId: row.avatar_id, frameId: row.frame_id,
      role: row.role, roleLabel: row.role === 'manager' ? 'مدیر گروه' : row.role === 'leader' ? 'لیدر گروه' : 'عضو',
      joinedAt: row.joined_at
    })) });
  } catch (error) { next(error); }
});

app.post('/api/v1/groups/:groupId/join', auth, async (req, res, next) => {
  try {
    const groupId = z.string().uuid().safeParse(req.params.groupId);
    if (!groupId.success) return fail(res, 400, 'VALIDATION_ERROR', 'شناسه گروه معتبر نیست.');
    const result = await withTransaction(pool, async client => {
      const found = await client.query('SELECT * FROM player_groups WHERE id = $1 FOR UPDATE', [groupId.data]);
      const group = found.rows[0];
      if (!group) return { error: 'GROUP_NOT_FOUND' };
      const existing = await client.query('SELECT membership_status FROM player_group_members WHERE group_id = $1 AND player_id = $2', [group.id, req.auth.sub]);
      if (existing.rowCount && existing.rows[0].membership_status === 'active') return { status: 'active' };
      const status = group.visibility === 'approval' ? 'pending' : group.visibility === 'private' ? 'private_denied' : 'active';
      if (status === 'private_denied') return { error: 'INVITATION_REQUIRED' };
      await client.query(
        `INSERT INTO player_group_members(group_id, player_id, role, membership_status)
         VALUES ($1,$2,'member',$3)
         ON CONFLICT (group_id, player_id) DO UPDATE SET membership_status = EXCLUDED.membership_status`,
        [group.id, req.auth.sub, status]
      );
      await client.query(
        "INSERT INTO player_group_audit(group_id, actor_id, target_id, action, details) VALUES ($1,$2,$2,'join_requested',$3::jsonb)",
        [group.id, req.auth.sub, JSON.stringify({ status })]
      );
      return { status };
    });
    if (result.error === 'GROUP_NOT_FOUND') return fail(res, 404, result.error, 'گروه پیدا نشد.');
    if (result.error === 'INVITATION_REQUIRED') return fail(res, 403, result.error, 'برای ورود به این گروه دعوت‌نامه لازم است.');
    res.json({ membershipStatus: result.status, message: result.status === 'pending' ? 'درخواست عضویت ثبت شد.' : 'عضویت گروه فعال شد.' });
  } catch (error) { next(error); }
});

app.post('/api/v1/groups/:groupId/leader', auth, async (req, res, next) => {
  try {
    const groupId = z.string().uuid().safeParse(req.params.groupId);
    const targetId = z.string().uuid().safeParse(req.body?.playerId);
    if (!groupId.success || !targetId.success) return fail(res, 400, 'VALIDATION_ERROR', 'شناسه گروه یا کاربر معتبر نیست.');
    const result = await withTransaction(pool, async client => {
      const groupResult = await client.query('SELECT * FROM player_groups WHERE id = $1 FOR UPDATE', [groupId.data]);
      const group = groupResult.rows[0];
      if (!group) return { error: 'GROUP_NOT_FOUND' };
      const actorRole = await client.query(
        "SELECT role FROM player_group_members WHERE group_id = $1 AND player_id = $2 AND membership_status = 'active'",
        [group.id, req.auth.sub]
      );
      if (group.creator_id !== req.auth.sub && !['manager', 'leader'].includes(actorRole.rows[0]?.role)) return { error: 'FORBIDDEN' };
      const target = await client.query(
        "SELECT 1 FROM player_group_members WHERE group_id = $1 AND player_id = $2 AND membership_status = 'active'",
        [group.id, targetId.data]
      );
      if (!target.rowCount) return { error: 'TARGET_NOT_MEMBER' };
      await client.query("UPDATE player_group_members SET role = 'member' WHERE group_id = $1 AND role = 'leader'", [group.id]);
      await client.query("UPDATE player_group_members SET role = 'leader' WHERE group_id = $1 AND player_id = $2", [group.id, targetId.data]);
      await client.query('UPDATE player_groups SET leader_id = $2, updated_at = NOW() WHERE id = $1', [group.id, targetId.data]);
      await client.query(
        "INSERT INTO player_group_audit(group_id, actor_id, target_id, action) VALUES ($1,$2,$3,'leader_assigned')",
        [group.id, req.auth.sub, targetId.data]
      );
      return { leaderId: targetId.data };
    });
    if (result.error === 'GROUP_NOT_FOUND') return fail(res, 404, result.error, 'گروه پیدا نشد.');
    if (result.error === 'FORBIDDEN') return fail(res, 403, result.error, 'اجازه تغییر لیدر این گروه را ندارید.');
    if (result.error === 'TARGET_NOT_MEMBER') return fail(res, 400, result.error, 'لیدر باید عضو فعال گروه باشد.');
    res.json({ leaderId: result.leaderId });
  } catch (error) { next(error); }
});

app.post('/api/v1/groups/:groupId/leave', auth, async (req, res, next) => {
  try {
    const groupId = z.string().uuid().safeParse(req.params.groupId);
    if (!groupId.success) return fail(res, 400, 'VALIDATION_ERROR', 'شناسه گروه معتبر نیست.');
    const result = await withTransaction(pool, async client => {
      const groupResult = await client.query('SELECT * FROM player_groups WHERE id = $1 FOR UPDATE', [groupId.data]);
      const group = groupResult.rows[0];
      if (!group) return { error: 'GROUP_NOT_FOUND' };
      if (group.creator_id === req.auth.sub) return { error: 'TRANSFER_REQUIRED' };
      const deleted = await client.query('DELETE FROM player_group_members WHERE group_id = $1 AND player_id = $2', [group.id, req.auth.sub]);
      if (!deleted.rowCount) return { error: 'NOT_MEMBER' };
      if (group.leader_id === req.auth.sub) await client.query('UPDATE player_groups SET leader_id = NULL WHERE id = $1', [group.id]);
      await client.query(
        "INSERT INTO player_group_audit(group_id, actor_id, target_id, action) VALUES ($1,$2,$2,'member_left')",
        [group.id, req.auth.sub]
      );
      return { ok: true };
    });
    if (result.error === 'GROUP_NOT_FOUND') return fail(res, 404, result.error, 'گروه پیدا نشد.');
    if (result.error === 'TRANSFER_REQUIRED') return fail(res, 409, result.error, 'پیش از خروج، مالکیت گروه را منتقل کنید یا گروه را ببندید.');
    if (result.error === 'NOT_MEMBER') return fail(res, 404, result.error, 'عضو این گروه نیستید.');
    res.json({ left: true });
  } catch (error) { next(error); }
});

app.use((error, _req, res, _next) => {
  console.error('Request failed:', error.message);
  if (res.headersSent) return;
  res.status(500).json({ error: { code: 'INTERNAL_ERROR', message: 'خطای داخلی سرور.' } });
});

async function shutdown(signal) {
  console.log(`Received ${signal}; shutting down gracefully.`);
  clearInterval(phaseTicker);
  server.close();
  wss.clients.forEach(ws => ws.close(1001, 'server shutdown'));
  try { await pool.end(); } finally { process.exit(0); }
}
process.once('SIGTERM', () => shutdown('SIGTERM'));
process.once('SIGINT', () => shutdown('SIGINT'));

server.listen(config.PORT, config.HOST, () => {
  console.log(`Mafia Radical API listening on ${config.HOST}:${config.PORT}`);
});

module.exports = { app, server, pool };
