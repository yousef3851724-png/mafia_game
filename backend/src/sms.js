'use strict';

const { config } = require('./config');

async function sendOtpSms(phone, code) {
  const provider = (config && config.smsProvider) || 'mock';

  if (provider === 'mock') {
    console.log(`[SMS-MOCK] to=${phone} code=${code}`);
    return { ok: true, provider: 'mock' };
  }

  if (provider === 'smsir') {
    const r = await fetch('https://api.sms.ir/v1/send/verify', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': config.smsApiKey,
      },
      body: JSON.stringify({
        mobile: phone,
        templateId: config.smsTemplateId,
        parameters: [{ name: 'CODE', value: code }],
      }),
    });
    if (!r.ok) throw new Error(`SMS send failed: ${r.status}`);
    return { ok: true, provider: 'smsir' };
  }

  if (provider === 'kavenegar') {
    const url = `https://api.kavenegar.com/v1/${config.smsApiKey}/verify/lookup.json`;
    const params = new URLSearchParams({
      receptor: phone,
      token: code,
      template: config.smsTemplateId || 'mafia-otp',
    });
    const r = await fetch(`${url}?${params}`);
    if (!r.ok) throw new Error(`SMS send failed: ${r.status}`);
    return { ok: true, provider: 'kavenegar' };
  }

  throw new Error(`Unknown SMS provider: ${provider}`);
}

module.exports = { sendOtpSms };
