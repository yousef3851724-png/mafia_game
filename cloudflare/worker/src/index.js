import { handleLobby } from './lobby.js';
export { LobbyRoom } from './lobby.js';
import { handleRooms } from './rooms.js';
import { handlePayments } from './payments.js';
import { hashPassword, safeEqual, signJwt, verifyJwt } from './auth.js';

const json = (data, status = 200) =>
  Response.json(data, { status, headers: { 'cache-control': 'no-store' } });
const err = (code, message, status) => json({ error: { code, message } }, status);
const validUser = (u) => typeof u === 'string' && /^[\p{L}\p{N}_-]{3,24}$/u.test(u);
const validPass = (p) => typeof p === 'string' && p.length >= 10 && p.length <= 128;

async function body(request) {
  try { return await request.json(); } catch { return {}; }
}

export default {
  async fetch(request, env) {
    const pathname = new URL(request.url).pathname.replace(/^\/api\/v1\//, '/api/');
    const method = request.method;

    if (method === 'GET' && pathname === '/health') {
      let database = 'missing';
      if (env.DB) {
        try {
          await env.DB.prepare('SELECT 1 AS ok').first();
          database = 'ok';
        } catch {
          database = 'unavailable';
        }
      }
      const jwt = env.JWT_SECRET ? 'configured' : 'missing';
      const websocket = env.LOBBY ? 'configured' : 'missing';
      const ready = database === 'ok' && jwt === 'configured' && websocket === 'configured';
      return json({
        service: 'Mafia Radical API Worker',
        status: ready ? 'ok' : 'degraded',
        database,
        jwt,
        websocket,
        phase: 'auth_rooms_payments'
      }, ready ? 200 : 503);
    }

    if (!env.DB || !env.JWT_SECRET) {
      return err('NOT_CONFIGURED', 'DB or JWT_SECRET missing', 503);
    }

    if (pathname === '/lobby' && request.headers.get('upgrade') === 'websocket') {
      const query = new URL(request.url).searchParams;
      const payload = await verifyJwt(query.get('token') || '', env.JWT_SECRET);
      if (!payload) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
      return handleLobby(request, env, payload, query.get('roomCode'));
    }

    if (pathname === '/api/rooms' || pathname.startsWith('/api/rooms/')) {
      const token = (request.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
      const payload = await verifyJwt(token, env.JWT_SECRET);
      if (!payload) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
      return handleRooms(request, env, pathname, payload.sub);
    }

    if (pathname.startsWith('/api/payments/')) {
      let userId = null;
      if (pathname === '/api/payments/create') {
        const token = (request.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
        const payload = await verifyJwt(token, env.JWT_SECRET);
        if (!payload) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
        userId = payload.sub;
      }
      const response = await handlePayments(request, env, pathname, userId);
      if (response) return response;
    }

    if (method === 'POST' && pathname === '/api/auth/register') {
      const input = await body(request);
      const username = typeof input.username === 'string' ? input.username.trim().toLowerCase() : '';
      const password = input.password;
      if (!validUser(username)) {
        return err('VALIDATION_ERROR', 'نام کاربری باید ۳ تا ۲۴ نویسه معتبر باشد.', 400);
      }
      if (!validPass(password)) {
        return err('VALIDATION_ERROR', 'گذرواژه باید بین ۱۰ تا ۱۲۸ کاراکتر باشد.', 400);
      }
      if (typeof input.referralCode === 'string' && input.referralCode.trim()) {
        return err('REFERRAL_NOT_AVAILABLE', 'کد دعوت هنوز در نسخه Cloudflare فعال نشده است.', 400);
      }

      const { hash, salt } = await hashPassword(password);
      const id = crypto.randomUUID();
      try {
        // Atomic insert into both account and legacy wallet tables.
        await env.DB.batch([
          env.DB.prepare(
            'INSERT INTO users (id, username, password_hash, salt, coins, diamonds) VALUES (?, ?, ?, ?, 500, 10)'
          ).bind(id, username, hash, salt),
          env.DB.prepare(
            'INSERT INTO players (id, coins, diamonds) VALUES (?, 500, 10)'
          ).bind(id)
        ]);
      } catch (error) {
        if (String(error).includes('UNIQUE')) {
          return err('USERNAME_TAKEN', 'این نام کاربری قبلاً ثبت شده است.', 409);
        }
        throw error;
      }

      const player = { id, username, coins: 500, diamonds: 10 };
      return json({
        token: await signJwt({ sub: id, username }, env.JWT_SECRET),
        player
      }, 201);
    }

    if (method === 'POST' && pathname === '/api/auth/login') {
      const input = await body(request);
      const username = typeof input.username === 'string' ? input.username.trim().toLowerCase() : '';
      const password = input.password;
      if (!validUser(username) || !validPass(password)) {
        return err('INVALID_CREDENTIALS', 'نام کاربری یا رمز اشتباه است.', 401);
      }
      const user = await env.DB.prepare(
        'SELECT * FROM users WHERE username = ?'
      ).bind(username).first();
      if (!user) return err('INVALID_CREDENTIALS', 'نام کاربری یا رمز اشتباه است.', 401);

      const { hash } = await hashPassword(password, user.salt);
      if (!safeEqual(hash, user.password_hash)) {
        return err('INVALID_CREDENTIALS', 'نام کاربری یا رمز اشتباه است.', 401);
      }
      return json({
        token: await signJwt({ sub: user.id, username: user.username }, env.JWT_SECRET),
        player: {
          id: user.id,
          username: user.username,
          coins: user.coins,
          diamonds: user.diamonds
        }
      });
    }

    if (method === 'GET' && pathname === '/api/me') {
      const token = (request.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
      const payload = await verifyJwt(token, env.JWT_SECRET);
      if (!payload) return err('UNAUTHORIZED', 'توکن نامعتبر', 401);
      const player = await env.DB.prepare(
        'SELECT id, username, coins, diamonds FROM users WHERE id = ?'
      ).bind(payload.sub).first();
      return player
        ? json({ player })
        : err('ACCOUNT_NOT_FOUND', 'حساب کاربری پیدا نشد.', 401);
    }

    return err('NOT_FOUND', 'route not found', 404);
  }
};
