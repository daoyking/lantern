// server/plans.js — 套餐目录（人民币，单位：分）
//
// 价格是可调参数：改这里即可，无需动路由。数量 quantity = 授权设备数，
// 首台包含在月费内，超出部分按 deviceCents 计价。

export const CURRENCY = 'cny';

export const PLANS = {
  free:  { id: 'free',  name: '免费版',  monthlyCents: 0,     deviceCents: 0,    maxDevices: 1  },
  basic: { id: 'basic', name: '基础版',  monthlyCents: 6800,  deviceCents: 2000, maxDevices: 3  },
  pro:   { id: 'pro',   name: '专业版',  monthlyCents: 9800,  deviceCents: 2500, maxDevices: 5  },
  ultra: { id: 'ultra', name: '旗舰版',  monthlyCents: 12800, deviceCents: 3000, maxDevices: 10 },
};

/** 月费金额（分）：首台含在月费里，第 N 台加 deviceCents */
export function planAmountCents(planId, quantity = 1) {
  const plan = PLANS[planId];
  if (!plan) return null;
  const q = Math.max(1, Number(quantity) || 1);
  return plan.monthlyCents + plan.deviceCents * (q - 1);
}

/** 分 → "¥98.00" */
export function formatCents(cents) {
  const sign = cents < 0 ? '-' : '';
  const abs = Math.abs(cents);
  return `${sign}¥${(abs / 100).toFixed(2)}`;
}

export function isValidPlan(planId) {
  return Object.hasOwn(PLANS, planId);
}
