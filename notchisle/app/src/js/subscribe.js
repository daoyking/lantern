// 订阅与结账（M4）：选择版本 → 模拟支付 → 生成订阅与许可证
import '../styles/main.css'
import { bootShared } from './shared.js'
import { api, PLAN_META, fmtCents, setBusy, toast } from './api.js'

bootShared()

const $ = (sel) => document.querySelector(sel)

const state = { plan: 'pro', quantity: 1, amountCents: null, busy: false }

const planButtons = [...document.querySelectorAll('[data-plan]')]

function selectPlan(planId) {
  state.plan = planId
  planButtons.forEach((btn) => {
    btn.setAttribute('aria-pressed', String(btn.dataset.plan === planId))
  })
  const meta = PLAN_META[planId]
  $('#pay-panel').classList.toggle('is-hidden', planId === 'free')
  if (planId === 'free') {
    $('#email-panel').classList.remove('is-hidden')
  }
  $('#device-unit').textContent = meta.device ? `每增加一台设备 +${fmtCents(meta.device)}/月` : '免费版不限制设备数量'
  updateSummary()
}

function quantityValue() {
  const raw = Number($('#quantity').value)
  return Math.min(9, Math.max(1, Number.isFinite(raw) && raw > 0 ? Math.floor(raw) : 1))
}

let summaryTimer = 0

async function updateSummary() {
  const planId = state.plan
  const qty = quantityValue()
  state.quantity = qty
  const meta = PLAN_META[planId]

  // 先本地估算，再用服务端 preview-invoice 校准
  $('#sum-plan').textContent = meta.name
  $('#sum-qty').textContent = `${qty} 台`
  const local = meta.price + meta.device * (qty - 1)
  renderTotal(local)

  clearTimeout(summaryTimer)
  summaryTimer = setTimeout(async () => {
    try {
      const res = await api('preview-invoice', { plan: planId, quantity: qty })
      state.amountCents = res.amountDue
      renderTotal(res.amountDue)
      $('#sum-total-note').textContent = `${res.planName} · ${qty} 台设备 · 每月自动续费（模拟）`
    } catch (e) {
      $('#summary-error').textContent = e.message
    }
  }, 180)
}

function renderTotal(cents) {
  $('#sum-total').textContent = fmtCents(cents)
  const deviceExtra = PLAN_META[state.plan].device * (state.quantity - 1)
  $('#sum-extra').textContent = deviceExtra ? fmtCents(deviceExtra) : '—'
  $('#submit-btn').textContent = state.plan === 'free' ? '创建免费账户' : `模拟支付 ${fmtCents(cents)}`
}

planButtons.forEach((btn) => btn.addEventListener('click', () => selectPlan(btn.dataset.plan)))
$('#quantity').addEventListener('input', updateSummary)

$('#card-number').addEventListener('input', (e) => {
  const digits = e.target.value.replace(/\D/g, '').slice(0, 16)
  e.target.value = digits.replace(/(.{4})/g, '$1 ').trim()
})
$('#card-expiry').addEventListener('input', (e) => {
  const digits = e.target.value.replace(/\D/g, '').slice(0, 4)
  e.target.value = digits.length > 2 ? `${digits.slice(0, 2)}/${digits.slice(2)}` : digits
})
$('#card-cvc').addEventListener('input', (e) => {
  e.target.value = e.target.value.replace(/\D/g, '').slice(0, 4)
})

$('#checkout-form').addEventListener('submit', async (e) => {
  e.preventDefault()
  if (state.busy) return
  const email = $('#email').value.trim()
  const err = $('#summary-error')
  err.textContent = ''
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    err.textContent = '请填写用于接收许可证的有效邮箱'
    $('#email').focus()
    return
  }
  const btn = $('#submit-btn')
  try {
    state.busy = true
    setBusy(btn, true, '处理中…')
    const res = await api('create-subscription', {
      plan: state.plan,
      quantity: state.quantity,
      email,
    })
    localStorage.setItem('notchisle-last-order', JSON.stringify({
      email,
      plan: res.plan,
      planName: PLAN_META[res.plan]?.name || res.plan,
      quantity: res.quantity,
      amountFormatted: res.amountFormatted,
      subscriptionId: res.subscriptionId,
      licenseKey: res.licenseKey,
      createdAt: new Date().toISOString(),
    }))
    location.href = './success.html'
  } catch (ex) {
    err.textContent = ex.message
    toast(ex.message)
  } finally {
    state.busy = false
    setBusy(btn, false)
  }
})

document.querySelectorAll('[data-year]').forEach((el) => { el.textContent = '2026' })

selectPlan('pro')
