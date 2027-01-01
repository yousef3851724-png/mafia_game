const { test } = require('node:test');
const assert = require('node:assert/strict');
const { normalizePhone, hashCode, generateCode, maskPhone } = require('../src/phone-auth');

test('normalizePhone accepts valid Iranian mobile numbers', () => {
  assert.equal(normalizePhone('09123456789'), '09123456789');
  assert.equal(normalizePhone('0912 345 6789'), '09123456789');
  assert.equal(normalizePhone('0912-345-6789'), '09123456789');
});

test('normalizePhone converts +98 and 98 prefixes to 09', () => {
  assert.equal(normalizePhone('+989123456789'), '09123456789');
  assert.equal(normalizePhone('989123456789'), '09123456789');
});

test('normalizePhone rejects invalid inputs', () => {
  assert.equal(normalizePhone(''), null);
  assert.equal(normalizePhone(null), null);
  assert.equal(normalizePhone(undefined), null);
  assert.equal(normalizePhone(12345), null);
  assert.equal(normalizePhone('08123456789'), null); // شروع نامعتبر
  assert.equal(normalizePhone('0912345678'), null);  // ۱۰ رقم
  assert.equal(normalizePhone('091234567890'), null); // ۱۲ رقم
  assert.equal(normalizePhone('abcd1234567'), null);
});

test('generateCode returns 6-digit string', () => {
  for (let i = 0; i < 50; i++) {
    const c = generateCode();
    assert.match(c, /^[0-9]{6}$/);
  }
});

test('generateCode produces distinct codes', () => {
  const set = new Set();
  for (let i = 0; i < 200; i++) set.add(generateCode());
  assert.ok(set.size > 150, `Too many collisions: ${set.size}/200`);
});

test('hashCode is deterministic and keyed', () => {
  const secret = 'x'.repeat(32);
  const a = hashCode(secret, '123456');
  const b = hashCode(secret, '123456');
  const c = hashCode('y'.repeat(32), '123456');
  assert.equal(a, b);
  assert.notEqual(a, c);
  assert.equal(a.length, 64); // sha256 hex
});

test('hashCode handles numeric codes', () => {
  const s = 'x'.repeat(32);
  assert.equal(hashCode(s, 123456), hashCode(s, '123456'));
});

test('maskPhone hides middle digits', () => {
  assert.equal(maskPhone('09123456789'), '0912****89');
  assert.equal(maskPhone(''), '***');
  assert.equal(maskPhone(null), '***');
});
