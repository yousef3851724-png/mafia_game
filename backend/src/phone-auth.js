'use strict';

const crypto = require('node:crypto');

const PHONE_RE = /^09\d{9}$/;

function normalizePhone(raw) {
  if (typeof raw !== 'string') return null;
  const p = raw.replace(/[\s-]/g, '')
               .replace(/^\+98/, '0')
               .replace(/^98/, '0');
  return PHONE_RE.test(p) ? p : null;
}

function hashCode(secret, code) {
  return crypto.createHmac('sha256', secret).update(String(code)).digest('hex');
}

function generateCode() {
  return String(crypto.randomInt(100000, 999999));
}

function maskPhone(phone) {
  if (!phone || phone.length < 10) return '***';
  return phone.slice(0, 4) + '****' + phone.slice(-2);
}

module.exports = { normalizePhone, hashCode, generateCode, maskPhone };
