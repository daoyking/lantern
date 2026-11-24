// 前端 API 客户端：所有请求走 /api（开发时 Vite 代理到 5174）
const BASE = '/api'

export async function api(path, payload = {}) {
  const res = await fetch(`${BASE}/${path}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(payload),
  })
  let data = null
  try {
    data = await res.json()
  } catch {
    data = null
  }
  if (!res.ok) {
    const message = (data && data.error) || `请求失败（HTTP ${res.status}）`
    const err = new Error(message)
    err.status = res.status
    throw err
  }
  return data ?? {}
}

export function fmtDate(iso) {
  if (!iso) return '—'
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return String(iso)
  const pad = (n) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
}

export function fmtDateTime(iso) {
  if (!iso) return '—'
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return String(iso)
  const pad = (n) => String(n).padStart(2, '0')
  return `${fmtDate(iso)} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

export function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (ch) => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;',
  })[ch])
}

export const PLAN_META = {
  free: { name: '免费版', price: 0, device: 0, tag: '长期免费' },
  basic: { name: '标准版', price: 6800, device: 2000, tag: '岛灵 Live' },
  pro: { name: '专业版', price: 9800, device: 2500, tag: '最受欢迎' },
  ultra: { name: '旗舰版', price: 12800, device: 3000, tag: '全部能力' },
}

export function fmtCents(cents) {
  return `¥${(cents / 100).toFixed(2)}`
}

export async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text)
    return true
  } catch {
    return false
  }
}

export function toast(message) {
  let el = document.getElementById('toast')
  if (!el) {
    el = document.createElement('div')
    el.id = 'toast'
    el.setAttribute('role', 'status')
    el.style.cssText = [
      'position:fixed', 'left:50%', 'bottom:34px', 'transform:translateX(-50%)',
      'padding:.7rem 1.2rem', 'border-radius:9999px', 'font-size:.85rem', 'font-weight:700',
      'background:var(--card-bg-hover)', 'color:var(--text-1)', 'border:1px solid var(--card-border)',
      'backdrop-filter:blur(12px)', 'z-index:200', 'opacity:0', 'transition:opacity .25s, transform .25s',
      'pointer-events:none',
    ].join(';')
    document.body.appendChild(el)
  }
  el.textContent = message
  el.style.opacity = '1'
  el.style.transform = 'translateX(-50%) translateY(-6px)'
  clearTimeout(toast._timer)
  toast._timer = setTimeout(() => {
    el.style.opacity = '0'
    el.style.transform = 'translateX(-50%)'
  }, 2200)
}

export function setBusy(button, busy, label) {
  if (!button) return
  if (busy) {
    button.dataset.originalLabel = button.textContent
    button.disabled = true
    button.textContent = label || '处理中…'
  } else {
    button.disabled = false
    if (button.dataset.originalLabel) {
      button.textContent = button.dataset.originalLabel
      delete button.dataset.originalLabel
    }
  }
}
