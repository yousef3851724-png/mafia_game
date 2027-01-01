-- جدول کدهای یک‌بارمصرف
CREATE TABLE IF NOT EXISTS otp_codes (
  id          BIGSERIAL PRIMARY KEY,
  phone       VARCHAR(11) NOT NULL,
  code_hash   TEXT        NOT NULL,
  expires_at  TIMESTAMPTZ NOT NULL,
  attempts    INT         NOT NULL DEFAULT 0,
  consumed_at TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_otp_phone_created
  ON otp_codes (phone, created_at DESC);

-- افزودن شماره تلفن به بازیکنان
ALTER TABLE players ADD COLUMN IF NOT EXISTS phone VARCHAR(11);
CREATE UNIQUE INDEX IF NOT EXISTS uq_players_phone
  ON players (phone) WHERE phone IS NOT NULL;

-- لاگ امنیتی احراز هویت
CREATE TABLE IF NOT EXISTS auth_audit (
  id         BIGSERIAL PRIMARY KEY,
  phone      VARCHAR(11),
  action     TEXT NOT NULL,
  ip         INET,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- اجازه دادن به حساب‌های بدون رمز (فقط OTP)
ALTER TABLE players ALTER COLUMN password_hash DROP NOT NULL;

-- اجازه دادن به حساب‌های بدون رمز (فقط OTP)
ALTER TABLE players ALTER COLUMN password_hash DROP NOT NULL;

-- (اگر در migrationهای قبلی نبود) افزودن is_guest
