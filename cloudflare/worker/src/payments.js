const PACKAGES = Object.freeze({
  coins_500: { toman: 25000, coins: 500, diamonds: 0 },
  diamonds_40: { toman: 50000, coins: 0, diamonds: 40 }
});

const json = (d, s = 200) =>
  Response.json(d, { status: s, headers: { 'cache-control': 'no-store' } });

async function zp(env, path, body) {
  const host = env.ZARINPAL_SANDBOX === 'false'
    ? 'payment.zarinpal.com'
    : 'sandbox.zarinpal.com';
  const response = await fetch(`https://${host}/pg/v4/payment/${path}.json`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', accept: 'application/json' },
    body: JSON.stringify({
      merchant_id: env.ZARINPAL_MERCHANT_ID,
      currency: 'IRT',
      ...body
    })
  });
  if (!response.ok) throw new Error('Payment provider unavailable');
  return { host, out: await response.json() };
}

const page = (ok) => new Response(
  `<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>مافیا رادیکال</title><body style="font-family:sans-serif;text-align:center;padding:40px"><h2>${ok ? 'پرداخت موفق بود ✅' : 'پرداخت ناموفق بود ❌'}</h2><p>به بازی برگردید.</p></body></html>`,
  { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' } }
);

const failPending = (env, id) =>
  env.DB.prepare(
    "UPDATE zp_payments SET status='failed' WHERE id=? AND status='pending'"
  ).bind(id).run();

export async function handlePayments(request, env, pathname, userId) {
  const method = request.method;

  if (method === 'GET' && pathname === '/api/payments/packages') {
    return json({ packages: PACKAGES });
  }

  if (method === 'POST' && pathname === '/api/payments/create') {
    if (!userId) return json({ error: { code: 'UNAUTHORIZED' } }, 401);
    if (!env.ZARINPAL_MERCHANT_ID) {
      return json({ error: { code: 'PAYMENTS_NOT_CONFIGURED' } }, 503);
    }

    let input = {};
    try { input = await request.json(); } catch {}
    const pkg = PACKAGES[input.packageId];
    if (!pkg) return json({ error: { code: 'INVALID_PACKAGE' } }, 400);

    try {
      const { host, out } = await zp(env, 'request', {
        amount: pkg.toman,
        description: `Mafia Radical ${input.packageId}`,
        callback_url: `${new URL(request.url).origin}/api/payments/verify`
      });
      if (out?.data?.code !== 100 || !out.data.authority) {
        return json({ error: { code: 'GATEWAY_ERROR' } }, 502);
      }

      const authority = String(out.data.authority);
      await env.DB.prepare(
        'INSERT INTO zp_payments (user_id, package_id, amount_toman, coins, diamonds, authority) VALUES (?,?,?,?,?,?)'
      ).bind(userId, input.packageId, pkg.toman, pkg.coins, pkg.diamonds, authority).run();

      return json({ payUrl: `https://${host}/pg/StartPay/${encodeURIComponent(authority)}` }, 201);
    } catch {
      return json({ error: { code: 'PAYMENT_CREATE_FAILED' } }, 502);
    }
  }

  if (method === 'GET' && pathname === '/api/payments/verify') {
    const query = new URL(request.url).searchParams;
    const authority = String(query.get('Authority') || '');
    if (!authority || authority.length > 128) return page(false);

    try {
      const payment = await env.DB.prepare(
        'SELECT * FROM zp_payments WHERE authority = ?'
      ).bind(authority).first();
      if (!payment) return page(false);
      if (payment.status === 'paid') return page(true);
      if (payment.status !== 'pending') return page(false);
      if (query.get('Status') !== 'OK') {
        await failPending(env, payment.id);
        return page(false);
      }
      if (!env.ZARINPAL_MERCHANT_ID) return page(false);

      const { out } = await zp(env, 'verify', {
        amount: payment.amount_toman,
        authority
      });
      const code = out?.data?.code;
      if (code !== 100 && code !== 101) {
        await failPending(env, payment.id);
        return page(false);
      }

      const reference = String(out.data.ref_id || '');
      // D1 batch is transactional. Only the request that changes pending -> paid
      // (changes() = 1) can credit both wallet representations. Repeated callbacks
      // see changes() = 0 and cannot duplicate coins or diamonds.
      await env.DB.batch([
        env.DB.prepare(
          "UPDATE zp_payments SET status='paid', ref_id=?, paid_at=strftime('%s','now') WHERE id=? AND status='pending'"
        ).bind(reference, payment.id),
        env.DB.prepare(
          'UPDATE users SET coins = coins + ?, diamonds = diamonds + ? WHERE id = ? AND changes() = 1'
        ).bind(payment.coins, payment.diamonds, payment.user_id),
        env.DB.prepare(
          'UPDATE players SET coins = coins + ?, diamonds = diamonds + ? WHERE id = ? AND changes() = 1'
        ).bind(payment.coins, payment.diamonds, payment.user_id)
      ]);
      return page(true);
    } catch {
      return page(false);
    }
  }

  return null;
}
