'use strict';

const { z } = require('zod');

const schema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  HOST: z.string().default('0.0.0.0'),
  PORT: z.coerce.number().int().min(1).max(65535).default(3000),
  DATABASE_URL: z.string().min(1, 'DATABASE_URL is required'),
  DATABASE_SSL: z.enum(['true', 'false']).default('false'),
  JWT_SECRET: z.string().min(32, 'JWT_SECRET must contain at least 32 characters'),
  JWT_EXPIRES_IN: z.string().default('7d'),
  CORS_ORIGINS: z.string().default(''),
  TRUST_PROXY: z.coerce.number().int().min(0).max(5).default(0),
  OPENAI_API_KEY: z.string().optional().default(''),
  OPENAI_MODEL: z.string().trim().min(1).default('gpt-4.1-mini'),
  ZARINPAL_MERCHANT_ID: z.string().optional().default(''),
  ZARINPAL_SANDBOX: z.enum(['true', 'false']).default('true'),
  PUBLIC_BASE_URL: z.string().optional().default(''),

  // ---- Phone OTP Auth ----
  OTP_SECRET: z.string().optional().default(''),
  OTP_TTL_SECONDS: z.coerce.number().int().min(60).max(600).default(120),
  OTP_MAX_ATTEMPTS: z.coerce.number().int().min(1).max(10).default(5),
  OTP_RESEND_SECONDS: z.coerce.number().int().min(30).max(300).default(60),
  SMS_PROVIDER: z.enum(['mock', 'smsir', 'kavenegar']).default('mock'),
  SMS_API_KEY: z.string().optional().default(''),
  SMS_SENDER: z.string().optional().default(''),
  SMS_TEMPLATE_ID: z.string().optional().default('')
});

function loadConfig(env = process.env) {
  const parsed = schema.safeParse(env);
  if (!parsed.success) {
    const details = parsed.error.issues.map(issue => `${issue.path.join('.')}: ${issue.message}`).join('; ');
    throw new Error(`Invalid backend configuration: ${details}`);
  }
  const value = parsed.data;

  // در production، OTP_SECRET باید صریحاً ست شود
  let otpSecret = value.OTP_SECRET;
  if (value.NODE_ENV === 'production' && otpSecret.length < 32) {
    throw new Error('Invalid backend configuration: OTP_SECRET must contain at least 32 characters in production');
  }
  // در dev/test: اگر ست نشده باشد از JWT_SECRET استفاده می‌کنیم (همان ۳۲+ کاراکتر)
  if (otpSecret.length < 32) {
    otpSecret = value.JWT_SECRET;
  }

  return Object.freeze({
    ...value,
    OTP_SECRET: otpSecret,
    DATABASE_SSL: value.DATABASE_SSL === 'true',
    ZARINPAL_SANDBOX: value.ZARINPAL_SANDBOX === 'true',
    CORS_ORIGINS: value.CORS_ORIGINS.split(',').map(x => x.trim()).filter(Boolean)
  });
}

module.exports = { loadConfig };
