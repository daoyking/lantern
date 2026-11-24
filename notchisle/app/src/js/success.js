// 结账成功页：展示订单与许可证，引导安装与绑定
import '../styles/main.css'
import { bootShared } from './shared.js'
import { esc, fmtDateTime, copyText, toast } from './api.js'

bootShared()

const $ = (sel) => document.querySelector(sel)
const KEY = 'notchisle-last-order'

let order = null
try {
  order = JSON.parse(localStorage.getItem(KEY) || 'null')
} catch {
  order = null
}

function render(order) {
  if (!order || !order.licenseKey) {
    $('#order-panel').hidden = true
    $('#empty-state').hidden = false
    return
  }
  $('#order-panel').hidden = false
  $('#empty-state').hidden = true
  $('#order-plan').textContent = `${order.planName} · ${order.quantity} 台设备`
  $('#order-amount').textContent = order.amountFormatted
  $('#order-email').textContent = order.email
  $('#order-time').textContent = fmtDateTime(order.createdAt)
  $('#order-id').textContent = order.subscriptionId
  $('#license-value').textContent = order.licenseKey
  document.title = `开通成功 · ${order.planName} · 灵屿 NotchIsle`
}

render(order)

document.addEventListener('click', async (e) => {
  const btn = e.target.closest('[data-action]')
  if (!btn) return
  if (btn.dataset.action === 'copy-license') {
    const ok = await copyText(order?.licenseKey || '')
    toast(ok ? '许可证已复制' : '复制失败，请手动选择')
  }
})

document.querySelectorAll('[data-year]').forEach((el) => { el.textContent = '2026' })
