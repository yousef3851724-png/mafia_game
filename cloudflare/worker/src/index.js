import { handleLobby } from './lobby.js';
export { LobbyRoom } from './lobby.js';
import { handleRooms } from './rooms.js';
import { handlePayments } from './payments.js';
import { hashPassword, safeEqual, signJwt, verifyJwt } from './auth.js';

const json = (data, status = 200) =>
  Response.json(data, { status, headers: { 'cache-control': 'no-store' } });
const err = (code, message, status) => json({ error: { code, message } }, status);
const validUser = (u) => typeof u === 'string' && /^[\\w\\u0600-\\u06FF]{3,20}$/.test(u);
const validPass = (p) => typeof p === 'string' && p.length >= 6 && p.length <= 100;
const normalizeUsername = (username) => username.trim().toLowerCase();

async function body(request) {
  try { return await request.json(); } catch { return {}; }
}

export default {
  async fetch(request, env) {
    const pathname = new URL(request.url).pathname.replace(/^\\/api\\/v1\\//, '/api/');
    const m = request.method;

    if (m === 'GET' && pathname === '/health') {
      return json({
        service: 'Mafia Radical API Worker',
        status: 'ok',
        database: env.DB ? 'configured' : 'not_configured',
        websocket: env.LOBBY ? 'configured' : 'not_configured',
        phase: 'players_auth_rooms_payments'
      });
    }

    if (!env.DB || !env.JWT_SECRET) return err('NOT_CONFIGURED', 'DB or JWT_SECRET missing', 503);

    if (pathname === '/lobby' && request.headers.get('upgrade') === 'websocket') {
      const q = new URL(request.url).searchParams;
      const pl = await verifyJwt(q.get('token') || '', env.JWT_SECRET);
      if (!pl) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
      return handleLobby(request, env, pl, q.get('roomCode'));
    }

    if (pathname === '/api/rooms' || pathname.startsWith('/api/rooms/')) {
      const token = (request.headers.get('authorization') || '').replace(/^Bearer /, '');
      const pl = await verifyJwt(token, env.JWT_SECRET);
      if (!pl) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
      return handleRooms(request, env, pathname, pl.sub);
    }

    if (pathname.startsWith('/api/payments/')) {
      let userId = null;
      if (pathname === '/api/payments/create') {
        const token = (request.headers.get('authorization') || '').replace(/^Bearer /, '');
        const pl = await verifyJwt(token, env.JWT_SECRET);
        if (!pl) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
        userId = pl.sub;
      }
      const r = await handlePayments(request, env, pathname, userId);
      if (r) return r;
    }

    if (m === 'POST' && pathname === '/api/auth/register') {
      const { username, password } = await body(request);
      if (!validUser(username)) return err('BAD_USERNAME', 'نام کاربری ۳ تا ۲۰ کاراکتر', 400);
      if (!validPass(password)) return err('BAD_PASSWORD', 'رمز حداقل ۶ کاراکتر', 400);
      const displayUsername = username.trim();
      const usernameNormalized = normalizeUsername(displayUsername);
      const { hash, salt } = await hashPassword(password);
      const id = crypto.randomUUID();
      try {
        await env.DB.prepare(
          "INSERT INTO players (id, username, username_normalized, password_hash, salt, coins, diamonds, created_at) VALUES (?, ?, ?, ?, ?, 500, 10, strftime('%s','now'))"
        ).bind(id, displayUsername, usernameNormalized, hash, salt).run();
      } catch (e) {
        if (String(e).includes('UNIQUE')) return err('USERNAME_TAKEN', 'این نام قبلاً گرفته شده', 409);
        throw e;
      }
      // Only a new account receives these defaults; all pre-existing player balances remain unchanged.
      return json({
        token: await signJwt({ sub: id, username: displayUsername }, env.JWT_SECRET),
        user: { id, username: displayUsername, coins: 500, diamonds: 10 }
      }, 201);
    }

    if (m === 'POST' && pathname === '/api/auth/login') {
      const { username, password } = await body(request);
      if (!validUser(username) || !validPass(password)) return err('BAD_CREDENTIALS', 'نام کاربری یا رمز اشتباه', 401);
      const normalized = normalizeUsername(username);
      const player = await env.DB.prepare(
        'SELECT id, username, password_hash, salt, coins, diamonds FROM players WHERE username_normalized = ?'
      ).bind(normalized).first();
      if (!player || typeof player.password_hash !== 'string' || typeof player.salt !== 'string') {
        return err('BAD_CREDENTIALS', 'نام کاربری یا رمز اشتباه', 401);
      }
      const { hash } = await hashPassword(password, player.salt);
      if (!safeEqual(hash, player.password_hash)) return err('BAD_CREDENTIALS', 'نام کاربری یا رمز اشتباه', 401);
      return json({
        token: await signJwt({ sub: player.id, username: player.username }, env.JWT_SECRET),
        user: { id: player.id, username: player.username, coins: player.coins, diamonds: player.diamonds }
      });
    }

    if (m === 'GET' && pathname === '/api/me') {
      const token = (request.headers.get('authorization') || '').replace(/^Bearer /, '');
      const payload = await verifyJwt(token, env.JWT_SECRET);
      if (!payload) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
      const player = await env.DB.prepare(
        'SELECT id, username, coins, diamonds FROM players WHERE id = ? AND username IS NOT NULL'
      ).bind(payload.sub).first();
      return player ? json({ user: player }) : err('NOT_FOUND', 'کاربر پیدا نشد', 404);
    }

    return err('NOT_FOUND', 'route not found', 404);
  }
};
