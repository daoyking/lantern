// server/app.js — 灵屿 NotchIsle 后端 API（Hono + node:sqlite）
//
// 契约见 sapphire-site-recon/notchisle-api-契约.md：
//   - 鉴权：邮箱 OTP → sessionToken（90 天），portal 端点 email + sessionToken 双字段
//   - 支付：模拟桩（payments.provider = 'simulated'，即时成功）
//   - 所有响应 JSON；错误统一 {error: string} + 4xx/5xx

import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { openDb, nowIso, addDays, addMonths, uid, randomHex } from './db.js';
import { PLANS, CURRENCY, planAmountCents, formatCents, isValidPlan } from './plans.js';
import { deliverOtp } from './mail.js';

const db = openDb();

// ── 基础工具 ──────────────────────────────────────────────────────────────

class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function normEmail(raw) {
  const email = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  return EMAIL_RE.test(email) ? email : null;
}

async function body(c) {
  try {
    const data = await c.req.json();
    return data && typeof data === 'object' ? data : {};
  } catch {
    return {};
  }
}

function issueOtp(email, purpose) {
  db.prepare('DELETE FROM otps WHERE email = ? AND purpose = ? AND (used = 1 OR expires_at < ?)')
    .run(email, purpose, nowIso());
  const code = String(Math.floor(100_000 + Math.random() * 900_000));
  const expiresAt = new Date(Date.now() + 10 * 60_000).toISOString();
  db.prepare('INSERT INTO otps (email, purpose, code, expires_at, used) VALUES (?, ?, ?, ?, 0)')
    .run(email, purpose, code, expiresAt);
  deliverOtp(email, code, purpose);
  return code;
}

function consumeOtp(email, purpose, code) {
  const row = db.prepare(
    'SELECT rowid, * FROM otps WHERE email = ? AND purpose = ? AND used = 0 ORDER BY rowid DESC LIMIT 1'
  ).get(email, purpose);
  if (!row) throw new ApiError(401, '验证码已失效，请重新获取');
  if (String(code ?? '') !== row.code) throw new ApiError(401, '验证码不正确');
  if (new Date(row.expires_at) < new Date()) throw new ApiError(401, '验证码已过期，请重新获取');
  db.prepare('UPDATE otps SET used = 1 WHERE rowid = ?').run(row.rowid);
}

function ensureCustomer(email, name = null) {
  let customer = db.prepare('SELECT * FROM customers WHERE email = ?').get(email);
  if (!customer) {
    db.prepare('INSERT INTO customers (id, email, name, created_at) VALUES (?, ?, ?, ?)')
      .run(uid('cus'), email, name, nowIso());
    customer = db.prepare('SELECT * FROM customers WHERE email = ?').get(email);
  } else if (name && !customer.name) {
    db.prepare('UPDATE customers SET name = ? WHERE email = ?').run(name, email);
    customer = db.prepare('SELECT * FROM customers WHERE email = ?').get(email);
  }
  return customer;
}

function ensureLicenseKey(email) {
  let row = db.prepare('SELECT * FROM license_keys WHERE email = ?').get(email);
  if (!row) {
    const key = `NCH-${randomHex(2).toUpperCase()}-${randomHex(2).toUpperCase()}-${randomHex(2).toUpperCase()}-${randomHex(2).toUpperCase()}`;
    db.prepare('INSERT INTO license_keys (email, key, rotated_at) VALUES (?, ?, ?)')
      .run(email, key, nowIso());
    row = db.prepare('SELECT * FROM license_keys WHERE email = ?').get(email);
  }
  return row.key;
}

function createSession(email) {
  const token = randomHex(32);
  db.prepare('INSERT INTO sessions (token, email, expires_at) VALUES (?, ?, ?)')
    .run(token, email, addDays(90));
  return token;
}

function auth(data) {
  const email = normEmail(data.email);
  if (!email) throw new ApiError(400, '缺少或非法的 email');
  const token = typeof data.sessionToken === 'string' ? data.sessionToken : '';
  const session = db.prepare('SELECT * FROM sessions WHERE token = ? AND email = ?').get(token, email);
  if (!session) throw new ApiError(401, '登录已失效，请重新验证邮箱');
  if (new Date(session.expires_at) < new Date()) throw new ApiError(401, '登录已过期，请重新验证邮箱');
  const customer = db.prepare('SELECT * FROM customers WHERE email = ?').get(email);
  if (!customer) throw new ApiError(401, '账号不存在');
  return customer;
}

function devPayload(extra = {}) {
  return process.env.NOTCHISLE_DEV === '0' ? extra : { ...extra };
}

// ── 应用 ──────────────────────────────────────────────────────────────────

export const app = new Hono();

app.use('/api/*', cors());

app.onError((err, c) => {
  if (err instanceof ApiError) return c.json({ error: err.message }, err.status);
  console.error('[api] unhandled', err);
  return c.json({ error: '服务暂时不可用，请稍后重试' }, 500);
});

app.notFound((c) => c.json({ error: '接口不存在' }, 404));

// ── 健康检查 ──────────────────────────────────────────────────────────────

app.get('/api/health', (c) => c.json({ ok: true, service: 'notchisle-api', now: nowIso() }));

// ── 鉴权 ──────────────────────────────────────────────────────────────────

// 发送邮箱验证码（开发模式响应里带 devCode，便于本地联调）
app.post('/api/send-otp', async (c) => {
  const data = await body(c);
  const email = normEmail(data.email);
  if (!email) throw new ApiError(400, '请输入有效的邮箱地址');
  const purpose = typeof data.purpose === 'string' && data.purpose ? data.purpose : 'login';
  const code = issueOtp(email, purpose);
  return c.json(devPayload({ ok: true, expiresInSeconds: 600, ...(process.env.NOTCHISLE_DEV === '0' ? {} : { devCode: code }) }));
});

app.post('/api/verify-otp', async (c) => {
  const data = await body(c);
  const email = normEmail(data.email);
  if (!email) throw new ApiError(400, '请输入有效的邮箱地址');
  const existed = !!db.prepare('SELECT 1 FROM customers WHERE email = ?').get(email);
  consumeOtp(email, 'login', data.otpCode);
  const customer = ensureCustomer(email, typeof data.name === 'string' ? data.name : null);
  ensureLicenseKey(email);
  const token = createSession(email);
  return c.json({ sessionToken: token, isNewUser: !existed, name: customer.name ?? '' });
});

app.post('/api/register-free-customer', async (c) => {
  const data = await body(c);
  const email = normEmail(data.email);
  if (!email) throw new ApiError(400, '请输入有效的邮箱地址');
  const name = typeof data.name === 'string' ? data.name.trim().slice(0, 60) : '';
  ensureCustomer(email, name || null);
  const licenseKey = ensureLicenseKey(email);
  const token = createSession(email);
  return c.json({ sessionToken: token, licenseKey });
});

// ── Portal ────────────────────────────────────────────────────────────────

app.post('/api/get-dashboard-data', async (c) => {
  const customer = auth(await body(c));
  const email = customer.email;

  const subscriptions = db.prepare('SELECT * FROM subscriptions WHERE email = ? ORDER BY rowid DESC').all(email)
    .map((s) => {
      const plan = PLANS[s.plan] ?? PLANS.free;
      const amount = planAmountCents(s.plan, s.quantity) ?? 0;
      return {
        subscriptionId: s.id,
        subscriptionItemId: s.subscription_item_id,
        plan: s.plan,
        planName: plan.name,
        quantity: s.quantity,
        status: s.status,
        priceFormatted: `${formatCents(amount)}/月`,
        nextBillingDate: s.current_period_end,
        nextPaymentAmount: amount,
        nextPaymentAmountFormatted: formatCents(amount),
        trialDaysLeft: s.trial_days_left,
      };
    });

  const registeredDevices = db.prepare(
    'SELECT * FROM devices WHERE email = ? AND revoked_at IS NULL ORDER BY registered_at DESC'
  ).all(email).map((d) => ({
    deviceId: d.id, name: d.name, registeredAt: d.registered_at, licenseKey: d.license_key ?? '',
  }));

  const revokedDevices = db.prepare(
    'SELECT * FROM devices WHERE email = ? AND revoked_at IS NOT NULL ORDER BY revoked_at DESC'
  ).all(email).map((d) => ({
    deviceId: d.id, name: d.name, registeredAt: d.registered_at, revokedAt: d.revoked_at,
  }));

  const paymentMethods = db.prepare(
    'SELECT * FROM payment_methods WHERE email = ? ORDER BY is_default DESC, created_at DESC'
  ).all(email).map((p) => ({
    paymentMethodId: p.id, brand: p.brand, last4: p.last4, isDefault: !!p.is_default,
  }));

  const invoices = db.prepare('SELECT * FROM invoices WHERE email = ? ORDER BY created_at DESC').all(email)
    .map((i) => ({
      invoiceId: i.id, amountDue: i.amount_due, amountFormatted: formatCents(i.amount_due),
      currency: i.currency, created: i.created_at, state: i.state,
    }));

  const feedbackTickets = db.prepare('SELECT * FROM feedback_tickets WHERE email = ? ORDER BY created_at DESC').all(email)
    .map((f) => ({ topicId: f.id, title: f.title, issueNumber: f.issue_number, createdAt: f.created_at }));

  const billing = db.prepare('SELECT * FROM billing_profiles WHERE email = ?').get(email);

  return c.json({
    customer: { email, name: customer.name ?? '' },
    subscriptions,
    registeredDevices,
    revokedDevices,
    paymentMethods,
    invoices,
    licenseKey: ensureLicenseKey(email),
    feedbackTickets,
    billing: billing ? JSON.parse(billing.address_json ?? '{}') : null,
  });
});

app.post('/api/update-devices', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const name = typeof data.deviceName === 'string' ? data.deviceName.trim().slice(0, 80) : '';
  if (!name) throw new ApiError(400, '缺少设备名称');
  const key = ensureLicenseKey(customer.email);
  if (data.licenseKey && data.licenseKey !== key) throw new ApiError(400, '许可证密钥不匹配');
  const id = uid('dev');
  db.prepare('INSERT INTO devices (id, email, name, license_key, registered_at) VALUES (?, ?, ?, ?, ?)')
    .run(id, customer.email, name, key, nowIso());
  return c.json({ deviceId: id });
});

app.post('/api/portal-deregister-device', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const device = db.prepare('SELECT * FROM devices WHERE id = ? AND email = ?').get(data.deviceId, customer.email);
  if (!device) throw new ApiError(404, '设备不存在');
  if (!device.revoked_at) {
    db.prepare('UPDATE devices SET revoked_at = ? WHERE id = ?').run(nowIso(), device.id);
  }
  return c.json({ ok: true });
});

app.post('/api/delete-revoked-device', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const device = db.prepare('SELECT * FROM devices WHERE id = ? AND email = ?').get(data.deviceId, customer.email);
  if (!device) throw new ApiError(404, '设备不存在');
  if (!device.revoked_at) throw new ApiError(400, '仅可删除已解绑的设备');
  db.prepare('DELETE FROM devices WHERE id = ?').run(device.id);
  return c.json({ ok: true });
});

app.post('/api/regenerate-license-key', async (c) => {
  const customer = auth(await body(c));
  const key = `NCH-${randomHex(2).toUpperCase()}-${randomHex(2).toUpperCase()}-${randomHex(2).toUpperCase()}-${randomHex(2).toUpperCase()}`;
  const existing = db.prepare('SELECT 1 FROM license_keys WHERE email = ?').get(customer.email);
  if (existing) {
    db.prepare('UPDATE license_keys SET key = ?, rotated_at = ? WHERE email = ?').run(key, nowIso(), customer.email);
  } else {
    db.prepare('INSERT INTO license_keys (email, key, rotated_at) VALUES (?, ?, ?)').run(customer.email, key, nowIso());
  }
  return c.json({ licenseKey: key });
});

app.post('/api/send-profile-otp', async (c) => {
  const customer = auth(await body(c));
  const code = issueOtp(customer.email, 'profile.change');
  return c.json(devPayload({ ok: true, ...(process.env.NOTCHISLE_DEV === '0' ? {} : { devCode: code }) }));
});

app.post('/api/update-profile', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  if (typeof data.otpCode === 'string' && data.otpCode) {
    consumeOtp(customer.email, 'profile.change', data.otpCode);
  }
  const name = typeof data.name === 'string' ? data.name.trim().slice(0, 60) : '';
  if (!name) throw new ApiError(400, '缺少姓名');
  db.prepare('UPDATE customers SET name = ? WHERE email = ?').run(name, customer.email);
  return c.json({ ok: true });
});

app.post('/api/send-action-otp', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const intent = typeof data.intent === 'string' ? data.intent.trim() : '';
  if (!intent) throw new ApiError(400, '缺少操作意图');
  const code = issueOtp(customer.email, `action:${intent}`);
  return c.json(devPayload({ ok: true, ...(process.env.NOTCHISLE_DEV === '0' ? {} : { devCode: code }) }));
});

app.post('/api/cancel-subscription', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const sub = db.prepare('SELECT * FROM subscriptions WHERE id = ? AND email = ?')
    .get(data.subscriptionId, customer.email);
  if (!sub) throw new ApiError(404, '订阅不存在');
  consumeOtp(customer.email, 'action:cancel-subscription', data.otpCode);
  if (sub.status !== 'canceled') {
    db.prepare('UPDATE subscriptions SET status = ? WHERE id = ?').run('canceled', sub.id);
  }
  return c.json({ ok: true, effectiveAt: sub.current_period_end, status: 'canceled' });
});

app.post('/api/upgrade-plan', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const sub = db.prepare('SELECT * FROM subscriptions WHERE id = ? AND email = ?')
    .get(data.subscriptionId, customer.email);
  if (!sub) throw new ApiError(404, '订阅不存在');
  if (!isValidPlan(data.newPlan)) throw new ApiError(400, '未知套餐');
  const quantity = Math.max(1, Number(data.quantity ?? sub.quantity) || 1);
  const oldAmount = planAmountCents(sub.plan, sub.quantity) ?? 0;
  const newAmount = planAmountCents(data.newPlan, quantity) ?? 0;
  const proration = prorationFor(sub, newAmount, oldAmount);
  db.prepare('UPDATE subscriptions SET plan = ?, quantity = ?, subscription_item_id = ? WHERE id = ?')
    .run(data.newPlan, quantity, uid('si'), sub.id);
  if (proration.dueToday > 0) {
    const invoiceId = uid('in');
    db.prepare('INSERT INTO invoices (id, email, amount_due, currency, state, created_at) VALUES (?, ?, ?, ?, ?, ?)')
      .run(invoiceId, customer.email, proration.dueToday, CURRENCY, 'paid', nowIso());
    db.prepare('INSERT INTO payments (id, email, plan, amount_cents, status, provider, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(uid('pay'), customer.email, data.newPlan, proration.dueToday, 'succeeded', 'simulated', nowIso());
  }
  return c.json({
    ok: true,
    plan: data.newPlan,
    quantity,
    dueToday: proration.dueToday,
    dueTodayFormatted: formatCents(proration.dueToday),
  });
});

function prorationFor(sub, newAmountCents, oldAmountCents) {
  const periodEnd = new Date(sub.current_period_end).getTime();
  const remainingDays = Math.max(0, Math.min(30, Math.ceil((periodEnd - Date.now()) / 86_400_000)));
  const ratio = remainingDays / 30;
  const diff = newAmountCents - oldAmountCents;
  const dueToday = diff > 0 ? Math.round(diff * ratio) : 0;
  return { dueToday, remainingDays, nextCycleBaseAmount: newAmountCents };
}

app.post('/api/preview-proration', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const sub = db.prepare('SELECT * FROM subscriptions WHERE id = ? AND email = ?')
    .get(data.subscriptionId, customer.email);
  if (!sub) throw new ApiError(404, '订阅不存在');
  const newPlan = isValidPlan(data.newPlan) ? data.newPlan : sub.plan;
  const quantity = Math.max(1, Number(data.quantity ?? sub.quantity) || 1);
  const newAmount = planAmountCents(newPlan, quantity) ?? 0;
  const oldAmount = planAmountCents(sub.plan, sub.quantity) ?? 0;
  const proration = prorationFor(sub, newAmount, oldAmount);
  return c.json({
    nextCycleBaseAmount: proration.nextCycleBaseAmount,
    nextCycleBaseAmountFormatted: formatCents(proration.nextCycleBaseAmount),
    dueToday: proration.dueToday,
    dueTodayFormatted: formatCents(proration.dueToday),
    remainingDays: proration.remainingDays,
    currency: CURRENCY,
  });
});

app.post('/api/add-payment-method', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const count = db.prepare('SELECT COUNT(*) AS n FROM payment_methods WHERE email = ?').get(customer.email).n;
  const id = typeof data.paymentMethodId === 'string' && data.paymentMethodId.startsWith('pm_')
    ? data.paymentMethodId
    : uid('pm');
  db.prepare('INSERT INTO payment_methods (id, email, brand, last4, is_default, created_at) VALUES (?, ?, ?, ?, ?, ?)')
    .run(id, customer.email, '模拟卡', '4242', count === 0 ? 1 : 0, nowIso());
  return c.json({ ok: true, paymentMethodId: id });
});

app.post('/api/update-billing', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const address = data.address && typeof data.address === 'object' ? data.address : {};
  const existing = db.prepare('SELECT 1 FROM billing_profiles WHERE email = ?').get(customer.email);
  if (existing) {
    db.prepare('UPDATE billing_profiles SET address_json = ?, updated_at = ? WHERE email = ?')
      .run(JSON.stringify(address), nowIso(), customer.email);
  } else {
    db.prepare('INSERT INTO billing_profiles (email, address_json, updated_at) VALUES (?, ?, ?)')
      .run(customer.email, JSON.stringify(address), nowIso());
  }
  return c.json({ ok: true });
});

app.post('/api/set-default-payment-method', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const pm = db.prepare('SELECT * FROM payment_methods WHERE id = ? AND email = ?')
    .get(data.paymentMethodId, customer.email);
  if (!pm) throw new ApiError(404, '支付方式不存在');
  db.prepare('UPDATE payment_methods SET is_default = 0 WHERE email = ?').run(customer.email);
  db.prepare('UPDATE payment_methods SET is_default = 1 WHERE id = ?').run(pm.id);
  return c.json({ ok: true });
});

app.post('/api/delete-payment-method', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const pm = db.prepare('SELECT * FROM payment_methods WHERE id = ? AND email = ?')
    .get(data.paymentMethodId, customer.email);
  if (!pm) throw new ApiError(404, '支付方式不存在');
  db.prepare('DELETE FROM payment_methods WHERE id = ?').run(pm.id);
  if (pm.is_default) {
    const next = db.prepare('SELECT id FROM payment_methods WHERE email = ? ORDER BY created_at DESC LIMIT 1')
      .get(customer.email);
    if (next) db.prepare('UPDATE payment_methods SET is_default = 1 WHERE id = ?').run(next.id);
  }
  return c.json({ ok: true });
});

app.post('/api/submit-priority-feedback', async (c) => {
  const data = await body(c);
  const customer = auth(data);
  const title = typeof data.title === 'string' ? data.title.trim().slice(0, 120) : '';
  const comments = typeof data.comments === 'string' ? data.comments.trim().slice(0, 4000) : '';
  if (!title) throw new ApiError(400, '请填写反馈标题');
  if (!comments) throw new ApiError(400, '请填写反馈内容');
  const count = db.prepare('SELECT COUNT(*) AS n FROM feedback_tickets').get().n;
  const issueNumber = 1001 + count;
  const id = uid('fb');
  db.prepare('INSERT INTO feedback_tickets (id, email, title, comments_json, issue_number, created_at) VALUES (?, ?, ?, ?, ?, ?)')
    .run(id, customer.email, title, JSON.stringify([comments]), issueNumber, nowIso());
  return c.json({ issueNumber, topicId: id });
});

// ── Checkout（模拟支付）────────────────────────────────────────────────────

app.post('/api/preview-invoice', async (c) => {
  const data = await body(c);
  if (!isValidPlan(data.plan)) throw new ApiError(400, '未知套餐');
  const quantity = Math.max(1, Number(data.quantity) || 1);
  const amount = planAmountCents(data.plan, quantity);
  return c.json({
    plan: data.plan,
    planName: PLANS[data.plan].name,
    quantity,
    amountDue: amount,
    amountFormatted: formatCents(amount),
    currency: CURRENCY,
  });
});

app.post('/api/create-subscription', async (c) => {
  const data = await body(c);
  const email = normEmail(data.email);
  if (!email) throw new ApiError(400, '请输入有效的邮箱地址');
  if (!isValidPlan(data.plan)) throw new ApiError(400, '未知套餐');
  const quantity = Math.max(1, Number(data.quantity) || 1);
  const amount = planAmountCents(data.plan, quantity);
  ensureCustomer(email);
  ensureLicenseKey(email);

  const subscriptionId = uid('sub');
  const itemId = uid('si');
  db.prepare(`INSERT INTO subscriptions
      (id, email, plan, quantity, status, subscription_item_id, current_period_end, trial_days_left)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)`)
    .run(subscriptionId, email, data.plan, quantity, 'active', itemId, addMonths(1), 0);

  const invoiceId = uid('in');
  db.prepare('INSERT INTO invoices (id, email, amount_due, currency, state, created_at) VALUES (?, ?, ?, ?, ?, ?)')
    .run(invoiceId, email, amount, CURRENCY, amount > 0 ? 'paid' : 'paid', nowIso());
  if (amount > 0) {
    db.prepare('INSERT INTO payments (id, email, plan, amount_cents, status, provider, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(uid('pay'), email, data.plan, amount, 'succeeded', 'simulated', nowIso());
  }

  return c.json({
    subscriptionId,
    subscriptionItemId: itemId,
    status: 'active',
    plan: data.plan,
    quantity,
    amountDue: amount,
    amountFormatted: formatCents(amount),
    currency: CURRENCY,
    // 履约：结账成功页直接展示许可证，免二次登录
    licenseKey: ensureLicenseKey(email),
  });
});

export { db };
