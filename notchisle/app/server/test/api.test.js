// server/test/api.test.js — M3 后端契约冒烟测试（node:test，零网络）
//
// 覆盖：OTP 登录 → portal 全端点 → 模拟支付 checkout → 鉴权/参数错误。
// 运行：pnpm test:api

import { test } from 'node:test';
import assert from 'node:assert/strict';

process.env.NOTCHISLE_DB = ':memory:';
process.env.NOTCHISLE_DEV = '1';

const { app } = await import('../app.js');

const EMAIL = 'tester@notchisle.dev';

async function post(path, body = {}) {
  const res = await app.request(path, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
  return { status: res.status, json: await res.json() };
}

let token = '';

test('health 返回 ok', async () => {
  const res = await app.request('/api/health');
  assert.equal(res.status, 200);
  const json = await res.json();
  assert.equal(json.ok, true);
});

test('send-otp 返回 devCode，verify-otp 错误码拒绝', async () => {
  const sent = await post('/api/send-otp', { email: EMAIL });
  assert.equal(sent.status, 200);
  assert.equal(sent.json.ok, true);
  assert.match(sent.json.devCode, /^\d{6}$/);

  const bad = await post('/api/verify-otp', { email: EMAIL, otpCode: '000000' });
  assert.equal(bad.status, 401);

  const ok = await post('/api/verify-otp', { email: EMAIL, otpCode: sent.json.devCode });
  assert.equal(ok.status, 200);
  assert.match(ok.json.sessionToken, /^[0-9a-f]{64}$/);
  assert.equal(ok.json.isNewUser, true);
  token = ok.json.sessionToken;
});

test('verify-otp 验证码一次性：复用已用码被拒', async () => {
  const sent = await post('/api/send-otp', { email: EMAIL });
  await post('/api/verify-otp', { email: EMAIL, otpCode: sent.json.devCode });
  const reuse = await post('/api/verify-otp', { email: EMAIL, otpCode: sent.json.devCode });
  assert.equal(reuse.status, 401);
});

test('register-free-customer 返回 session 与许可证', async () => {
  const res = await post('/api/register-free-customer', { email: 'free@notchisle.dev', name: '免费用户' });
  assert.equal(res.status, 200);
  assert.match(res.json.sessionToken, /^[0-9a-f]{64}$/);
  assert.match(res.json.licenseKey, /^NCH(-[0-9A-F]{4}){4}$/);
});

test('get-dashboard-data 空账号形状正确', async () => {
  const res = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(res.status, 200);
  assert.deepEqual(res.json.subscriptions, []);
  assert.deepEqual(res.json.registeredDevices, []);
  assert.deepEqual(res.json.revokedDevices, []);
  assert.deepEqual(res.json.paymentMethods, []);
  assert.deepEqual(res.json.invoices, []);
  assert.deepEqual(res.json.feedbackTickets, []);
  assert.match(res.json.licenseKey, /^NCH(-[0-9A-F]{4}){4}$/);
});

test('鉴权失败：缺 sessionToken / 错 token 均 401', async () => {
  assert.equal((await post('/api/get-dashboard-data', { email: EMAIL })).status, 401);
  assert.equal((await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: 'deadbeef' })).status, 401);
});

test('preview-invoice 按套餐与数量计价', async () => {
  const pro3 = await post('/api/preview-invoice', { plan: 'pro', quantity: 3 });
  assert.equal(pro3.status, 200);
  assert.equal(pro3.json.amountDue, 9800 + 2500 * 2);
  assert.equal(pro3.json.amountFormatted, '¥148.00');
  assert.equal(pro3.json.currency, 'cny');

  const free = await post('/api/preview-invoice', { plan: 'free' });
  assert.equal(free.json.amountDue, 0);

  assert.equal((await post('/api/preview-invoice', { plan: 'nope' })).status, 400);
});

test('create-subscription 模拟支付即时成功并生成账单', async () => {
  const created = await post('/api/create-subscription', { plan: 'pro', quantity: 1, email: EMAIL });
  assert.equal(created.status, 200);
  assert.equal(created.json.status, 'active');
  assert.equal(created.json.amountDue, 9800);
  assert.match(created.json.licenseKey, /^NCH(-[0-9A-F]{4}){4}$/);
  assert.match(created.json.subscriptionId, /^sub_/);

  const dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.subscriptions.length, 1);
  assert.equal(dash.json.subscriptions[0].plan, 'pro');
  assert.equal(dash.json.subscriptions[0].status, 'active');
  assert.ok(new Date(dash.json.subscriptions[0].nextBillingDate) > new Date());
  assert.equal(dash.json.invoices.length, 1);
  assert.equal(dash.json.invoices[0].state, 'paid');
  assert.equal(dash.json.invoices[0].amountDue, 9800);
});

test('设备注册 → 解绑 → 删除', async () => {
  const dev = await post('/api/update-devices', { email: EMAIL, sessionToken: token, deviceName: 'Jindy 的 MacBook Pro' });
  assert.equal(dev.status, 200);
  assert.match(dev.json.deviceId, /^dev_/);

  let dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.registeredDevices.length, 1);
  assert.equal(dash.json.registeredDevices[0].name, 'Jindy 的 MacBook Pro');

  const off = await post('/api/portal-deregister-device', { email: EMAIL, sessionToken: token, deviceId: dev.json.deviceId });
  assert.equal(off.status, 200);
  dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.registeredDevices.length, 0);
  assert.equal(dash.json.revokedDevices.length, 1);

  const gone = await post('/api/delete-revoked-device', { email: EMAIL, sessionToken: token, deviceId: dev.json.deviceId });
  assert.equal(gone.status, 200);
  dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.revokedDevices.length, 0);
});

test('未解绑设备不可删除', async () => {
  const dev = await post('/api/update-devices', { email: EMAIL, sessionToken: token, deviceName: 'iPad' });
  const res = await post('/api/delete-revoked-device', { email: EMAIL, sessionToken: token, deviceId: dev.json.deviceId });
  assert.equal(res.status, 400);
});

test('regenerate-license-key 换新且旧值失效', async () => {
  const before = (await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token })).json.licenseKey;
  const rotated = await post('/api/regenerate-license-key', { email: EMAIL, sessionToken: token });
  assert.equal(rotated.status, 200);
  assert.notEqual(rotated.json.licenseKey, before);
  const dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.licenseKey, rotated.json.licenseKey);
});

test('preview-proration 与 upgrade-plan 按剩余天数折算', async () => {
  const dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  const sub = dash.json.subscriptions[0];

  const preview = await post('/api/preview-proration', {
    email: EMAIL, sessionToken: token, subscriptionId: sub.subscriptionId, newPlan: 'ultra',
  });
  assert.equal(preview.status, 200);
  assert.equal(preview.json.nextCycleBaseAmount, 12800);
  assert.ok(preview.json.dueToday > 0 && preview.json.dueToday <= 3000);
  assert.equal(preview.json.remainingDays > 25, true);

  const up = await post('/api/upgrade-plan', {
    email: EMAIL, sessionToken: token, subscriptionId: sub.subscriptionId, newPlan: 'ultra',
  });
  assert.equal(up.status, 200);
  assert.equal(up.json.plan, 'ultra');

  const after = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(after.json.subscriptions[0].plan, 'ultra');
  assert.equal(after.json.invoices.length, 2, 'proration 差额要落账单');
});

test('cancel-subscription 需要动作验证码', async () => {
  const dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  const sub = dash.json.subscriptions[0];

  const sent = await post('/api/send-action-otp', { email: EMAIL, sessionToken: token, intent: 'cancel-subscription' });
  assert.equal(sent.status, 200);
  assert.match(sent.json.devCode, /^\d{6}$/);

  const bad = await post('/api/cancel-subscription', {
    email: EMAIL, sessionToken: token, subscriptionId: sub.subscriptionId, otpCode: '111111',
  });
  assert.equal(bad.status, 401);

  const ok = await post('/api/cancel-subscription', {
    email: EMAIL, sessionToken: token, subscriptionId: sub.subscriptionId, otpCode: sent.json.devCode,
  });
  assert.equal(ok.status, 200);
  assert.equal(ok.json.status, 'canceled');
  assert.equal(ok.json.effectiveAt, sub.nextBillingDate);

  const after = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(after.json.subscriptions[0].status, 'canceled');
});

test('支付方式增删与默认切换', async () => {
  const first = await post('/api/add-payment-method', { email: EMAIL, sessionToken: token });
  assert.equal(first.status, 200);
  assert.match(first.json.paymentMethodId, /^pm_/);

  const second = await post('/api/add-payment-method', { email: EMAIL, sessionToken: token });
  let dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.paymentMethods.length, 2);
  assert.equal(dash.json.paymentMethods[0].isDefault, true);
  assert.equal(dash.json.paymentMethods[0].paymentMethodId, first.json.paymentMethodId);

  const def = await post('/api/set-default-payment-method', {
    email: EMAIL, sessionToken: token, paymentMethodId: second.json.paymentMethodId,
  });
  assert.equal(def.status, 200);
  dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.paymentMethods[0].paymentMethodId, second.json.paymentMethodId);

  const del = await post('/api/delete-payment-method', {
    email: EMAIL, sessionToken: token, paymentMethodId: first.json.paymentMethodId,
  });
  assert.equal(del.status, 200);
  dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.paymentMethods.length, 1);
});

test('update-billing 保存发票地址', async () => {
  const res = await post('/api/update-billing', {
    email: EMAIL, sessionToken: token,
    address: { name: '王小明', city: '上海', line1: '浦东新区 1 号' },
  });
  assert.equal(res.status, 200);
  const dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.billing.city, '上海');
});

test('priority feedback 发号递增', async () => {
  const one = await post('/api/submit-priority-feedback', {
    email: EMAIL, sessionToken: token, title: '想要更多主题', comments: '希望加一个暖色主题',
  });
  assert.equal(one.status, 200);
  assert.equal(one.json.issueNumber, 1001);
  const two = await post('/api/submit-priority-feedback', {
    email: EMAIL, sessionToken: token, title: '支持多屏', comments: '外接显示器时希望也能吸附',
  });
  assert.equal(two.json.issueNumber, 1002);
  assert.equal((await post('/api/submit-priority-feedback', { email: EMAIL, sessionToken: token, title: '' })).status, 400);
});

test('send-profile-otp + update-profile 改名', async () => {
  const sent = await post('/api/send-profile-otp', { email: EMAIL, sessionToken: token });
  assert.equal(sent.status, 200);
  const up = await post('/api/update-profile', {
    email: EMAIL, sessionToken: token, name: '岛主', otpCode: sent.json.devCode,
  });
  assert.equal(up.status, 200);
  const dash = await post('/api/get-dashboard-data', { email: EMAIL, sessionToken: token });
  assert.equal(dash.json.customer.name, '岛主');
});

test('参数校验与 404', async () => {
  assert.equal((await post('/api/update-devices', { email: EMAIL, sessionToken: token })).status, 400);
  assert.equal((await post('/api/send-otp', { email: 'not-an-email' })).status, 400);
  const res = await app.request('/api/nope', { method: 'POST' });
  assert.equal(res.status, 404);
});
