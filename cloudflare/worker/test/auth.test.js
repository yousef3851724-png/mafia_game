import test from 'node:test';
import assert from 'node:assert/strict';
import { signJwt, verifyJwt } from '../src/auth.js';

const secret = 'test-only-mafia-radical-secret-at-least-32-chars';
const decodePart = (part) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));

test('Worker JWT follows the backend issuer, audience and subject contract', async () => {
  const token = await signJwt({ sub: 'player-123', username: 'test_user' }, secret);
  const [header, payload] = token.split('.');
  assert.deepEqual(decodePart(header), { alg: 'HS256', typ: 'JWT' });
  assert.equal(decodePart(payload).iss, 'mafia-radical-api');
  assert.equal(decodePart(payload).aud, 'mafia-radical-app');
  assert.equal(typeof decodePart(payload).iat, 'number');
  assert.equal(typeof decodePart(payload).exp, 'number');
  const verified = await verifyJwt(token, secret);
  assert.equal(verified.sub, 'player-123');
  assert.equal(verified.username, 'test_user');
});

test('Worker JWT rejects a wrong secret', async () => {
  const token = await signJwt({ sub: 'player-123' }, secret);
  assert.equal(await verifyJwt(token, secret + '-wrong'), null);
});

test('Worker JWT rejects expired tokens', async () => {
  const token = await signJwt({ sub: 'player-123' }, secret, -1);
  assert.equal(await verifyJwt(token, secret), null);
});

test('Worker JWT rejects a tampered issuer or audience', async () => {
  const token = await signJwt({ sub: 'player-123' }, secret);
  const parts = token.split('.');
  const payload = decodePart(parts[1]);
  payload.iss = 'other-service';
  const altered = Buffer.from(JSON.stringify(payload)).toString('base64url');
  assert.equal(await verifyJwt(parts[0] + '.' + altered + '.' + parts[2], secret), null);
});
