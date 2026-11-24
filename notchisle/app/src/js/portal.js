// 账户中心：邮箱验证码登录 → 订阅 / 设备 / 许可证 / 发票 / 支付方式 / 反馈
import '../styles/main.css'
import { bootShared } from './shared.js'
import { api, fmtDate, fmtDateTime, esc, PLAN_META, fmtCents, copyText, toast, setBusy } from './api.js'

bootShared()

const KEY_EMAIL = 'notchisle-portal-email'
const KEY_TOKEN = 'notchisle-portal-token'

const $ = (sel, root = document) => root.querySelector(sel)
const $$ = (sel, root = document) => [...root.querySelectorAll(sel)]

const state = {
  email: localStorage.getItem(KEY_EMAIL) || '',
  token: localStorage.getItem(KEY_TOKEN) || '',
  data: null,
  cancelSubId: '',
  upgradeSubId: '',
}

/* ---------------- 登录 ---------------- */

function showAuth(message) {
  $('#auth-panel').classList.remove('is-hidden')
  $('#dashboard').classList.add('is-hidden')
  if (message) $('#auth-error').textContent = message
}

function showDashboard() {
  $('#auth-panel').classList.add('is-hidden')
  $('#dashboard').classList.remove('is-hidden')
}

function saveSession(email, token) {
  state.email = email
  state.token = token
  localStorage.setItem(KEY_EMAIL, email)
  localStorage.setItem(KEY_TOKEN, token)
}

function clearSession() {
  state.email = ''
  state.token = ''
  state.data = null
  localStorage.removeItem(KEY_EMAIL)
  localStorage.removeItem(KEY_TOKEN)
}

async function sendLoginOtp() {
  const email = $('#auth-email').value.trim()
  const err = $('#auth-error')
  err.textContent = ''
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    err.textContent = '请输入有效的邮箱地址'
    return
  }
  const btn = $('#send-otp')
  try {
    setBusy(btn, true, '发送中…')
    const res = await api('send-otp', { email })
    $('#auth-code-step').classList.remove('is-hidden')
    $('#auth-code-step-btn').classList.remove('is-hidden')
    $('#otp-hint').textContent = res.devCode
      ? `开发模式：验证码 ${res.devCode} 已自动填入（生产环境将发送到邮箱）`
      : `验证码已发送到 ${email}，10 分钟内有效`
    if (res.devCode) $('#auth-code').value = res.devCode
    $('#auth-code').focus()
    state.email = email
  } catch (e) {
    err.textContent = e.message
  } finally {
    setBusy(btn, false)
  }
}

async function login() {
  const email = state.email || $('#auth-email').value.trim()
  const otpCode = $('#auth-code').value.trim()
  const err = $('#auth-error')
  err.textContent = ''
  if (!/^\d{6}$/.test(otpCode)) {
    err.textContent = '请输入 6 位数字验证码'
    return
  }
  const btn = $('#login-btn')
  try {
    setBusy(btn, true, '登录中…')
    const res = await api('verify-otp', { email, otpCode })
    saveSession(res.email || email, res.sessionToken)
    await loadDashboard()
    toast(res.isNewUser ? '账户已创建，欢迎上岛' : '登录成功')
  } catch (e) {
    err.textContent = e.message
  } finally {
    setBusy(btn, false)
  }
}

/* ---------------- 数据 ---------------- */

async function loadDashboard() {
  const res = await api('get-dashboard-data', { email: state.email, sessionToken: state.token })
  state.data = res
  render(res)
  showDashboard()
}

function render(data) {
  const subs = data.subscriptions || []
  const active = subs.find((s) => s.status === 'active')

  $('#stat-license').textContent = data.licenseKey || '—'
  $('#stat-sub').textContent = active ? `${active.planName} · ${active.priceFormatted}/月` : '免费版'
  $('#stat-devices').textContent = `${(data.registeredDevices || []).length} 台`
  $('#license-value').textContent = data.licenseKey || '—'

  renderSubs(subs)
  renderDevices(data.registeredDevices || [], data.revokedDevices || [])
  renderInvoices(data.invoices || [])
  renderPaymentMethods(data.paymentMethods || [])
  renderFeedback(data.feedbackTickets || [])
}

function renderSubs(subs) {
  const list = $('#subs-list')
  const empty = $('#subs-empty')
  list.innerHTML = ''
  empty.classList.toggle('is-hidden', subs.length > 0)
  for (const sub of subs) {
    const statusBadge = sub.status === 'active'
      ? '<span class="badge badge-ok">生效中</span>'
      : sub.status === 'canceled'
        ? '<span class="badge badge-warn">已取消</span>'
        : `<span class="badge badge-muted">${esc(sub.status)}</span>`
    const upgradeOptions = Object.entries(PLAN_META)
      .filter(([id, meta]) => meta.price > (PLAN_META[sub.plan]?.price ?? 0))
      .map(([id, meta]) => `<option value="${id}">升级到${meta.name} · ${fmtCents(meta.price)}/月</option>`)
      .join('')
    const row = document.createElement('div')
    row.className = 'device-row'
    row.innerHTML = `
      <div class="meta">
        <strong>${esc(sub.planName)} ${statusBadge}</strong>
        <small>${esc(sub.priceFormatted)}/月 · 数量 ${sub.quantity} · 下次扣费 ${fmtDate(sub.nextBillingDate)} · ${esc(sub.nextPaymentAmountFormatted)}</small>
      </div>
      <div class="row-actions">
        ${sub.status === 'active' && upgradeOptions
          ? `<select class="select" data-role="upgrade-plan" data-sub="${sub.subscriptionId}" style="width:auto">${upgradeOptions}</select>
             <button class="btn btn-ghost" data-action="preview-upgrade" data-sub="${sub.subscriptionId}">升级</button>`
          : ''}
        ${sub.status === 'active'
          ? `<button class="btn btn-ghost" data-action="cancel-sub" data-sub="${sub.subscriptionId}" data-plan="${esc(sub.planName)}">取消订阅</button>`
          : ''}
      </div>`
    list.appendChild(row)
  }
}

function renderDevices(registered, revoked) {
  const list = $('#devices-list')
  list.innerHTML = ''
  if (!registered.length) list.innerHTML = '<p class="empty-note">还没有注册设备，安装 App 后输入许可证即可绑定。</p>'
  for (const dev of registered) {
    const row = document.createElement('div')
    row.className = 'device-row'
    row.innerHTML = `
      <div class="meta"><strong>${esc(dev.name)}</strong><small>注册于 ${fmtDate(dev.registeredAt)}</small></div>
      <div class="row-actions">
        <span class="badge badge-ok">已激活</span>
        <button class="btn btn-ghost" data-action="deregister" data-device="${dev.deviceId}">解绑</button>
      </div>`
    list.appendChild(row)
  }

  const revokedList = $('#revoked-list')
  revokedList.innerHTML = ''
  if (!revoked.length) revokedList.innerHTML = '<p class="empty-note">没有已解绑记录。</p>'
  for (const dev of revoked) {
    const row = document.createElement('div')
    row.className = 'device-row'
    row.innerHTML = `
      <div class="meta"><strong>${esc(dev.name)}</strong><small>解绑于 ${fmtDate(dev.revokedAt)}</small></div>
      <div class="row-actions">
        <span class="badge badge-muted">已解绑</span>
        <button class="btn btn-ghost" data-action="delete-revoked" data-device="${dev.deviceId}">删除记录</button>
      </div>`
    revokedList.appendChild(row)
  }
}

function renderInvoices(invoices) {
  const body = $('#invoices-body')
  body.innerHTML = ''
  if (!invoices.length) {
    body.innerHTML = '<tr><td colspan="4" class="empty-note">暂无发票。</td></tr>'
    return
  }
  for (const inv of invoices) {
    const stateLabel = inv.state === 'paid' ? '<span class="badge badge-ok">已支付</span>' : `<span class="badge badge-warn">${esc(inv.state)}</span>`
    const tr = document.createElement('tr')
    tr.innerHTML = `
      <td>${fmtDate(inv.created)}</td>
      <td>${esc(inv.amountFormatted)}</td>
      <td>${stateLabel}</td>
      <td><code style="font-size:.74rem;color:var(--text-muted)">${esc(inv.invoiceId)}</code></td>`
    body.appendChild(tr)
  }
}

function renderPaymentMethods(methods) {
  const list = $('#pm-list')
  list.innerHTML = ''
  if (!methods.length) list.innerHTML = '<p class="empty-note">还没有添加支付方式。</p>'
  for (const pm of methods) {
    const row = document.createElement('div')
    row.className = 'pm-row'
    row.innerHTML = `
      <div class="meta">
        <strong>${esc(pm.brand)} ···· ${esc(pm.last4)} ${pm.isDefault ? '<span class="badge badge-ok">默认</span>' : ''}</strong>
        <small>模拟卡，不会真实扣款</small>
      </div>
      <div class="row-actions">
        ${pm.isDefault ? '' : `<button class="btn btn-ghost" data-action="set-default-pm" data-pm="${pm.paymentMethodId}">设为默认</button>`}
        <button class="btn btn-ghost" data-action="delete-pm" data-pm="${pm.paymentMethodId}">删除</button>
      </div>`
    list.appendChild(row)
  }
}

function renderFeedback(tickets) {
  const list = $('#fb-list')
  list.innerHTML = ''
  if (!tickets.length) {
    list.innerHTML = '<p class="empty-note">还没有提交过反馈。</p>'
    return
  }
  for (const t of tickets) {
    const row = document.createElement('div')
    row.className = 'device-row'
    row.innerHTML = `
      <div class="meta"><strong>#${t.issueNumber} ${esc(t.title)}</strong><small>提交于 ${fmtDate(t.createdAt)}</small></div>
      <span class="badge badge-warn">处理中</span>`
    list.appendChild(row)
  }
}

/* ---------------- 动作 ---------------- */

async function withReload(fn, okMessage) {
  try {
    await fn()
    if (okMessage) toast(okMessage)
    await loadDashboard()
  } catch (e) {
    toast(e.message)
  }
}

function openCancel(subId, planName) {
  state.cancelSubId = subId
  $('#cancel-desc').textContent = `取消后「${planName}」在当前计费周期结束时失效，期间仍可正常使用；验证码会发送到 ${state.email}。`
  $('#cancel-code').value = ''
  $('#cancel-error').textContent = ''
  $('#cancel-modal').classList.remove('is-hidden')
  $('#cancel-code').focus()
}

function closeCancel() {
  $('#cancel-modal').classList.add('is-hidden')
}

async function sendCancelOtp() {
  const btn = $('[data-action="send-cancel-otp"]')
  try {
    setBusy(btn, true, '发送中…')
    const res = await api('send-action-otp', {
      email: state.email, sessionToken: state.token, intent: 'cancel-subscription',
    })
    if (res.devCode) {
      $('#cancel-code').value = res.devCode
      $('#cancel-error').textContent = `开发模式：验证码 ${res.devCode} 已自动填入`
    } else {
      $('#cancel-error').textContent = '验证码已发送，请查收邮箱'
    }
  } catch (e) {
    $('#cancel-error').textContent = e.message
  } finally {
    setBusy(btn, false)
  }
}

async function confirmCancel() {
  const btn = $('[data-action="confirm-cancel"]')
  const otpCode = $('#cancel-code').value.trim()
  try {
    setBusy(btn, true, '取消中…')
    await api('cancel-subscription', {
      email: state.email, sessionToken: state.token, subscriptionId: state.cancelSubId, otpCode,
    })
    closeCancel()
    toast('订阅已取消，到期前仍可使用')
    await loadDashboard()
  } catch (e) {
    $('#cancel-error').textContent = e.message
  } finally {
    setBusy(btn, false)
  }
}

async function openUpgrade(subId) {
  state.upgradeSubId = subId
  const select = $(`[data-role="upgrade-plan"][data-sub="${subId}"]`)
  if (!select) return
  $('#upgrade-modal').classList.remove('is-hidden')
  $('#upgrade-error').textContent = ''
  $('#upgrade-plan').innerHTML = select.innerHTML
  $('#upgrade-plan').value = select.value
  await previewUpgrade()
}

async function previewUpgrade() {
  const newPlan = $('#upgrade-plan').value
  try {
    const res = await api('preview-proration', {
      email: state.email, sessionToken: state.token, subscriptionId: state.upgradeSubId, newPlan,
    })
    $('#upgrade-preview').innerHTML = `
      <div class="summary-row"><span>升级后月费</span><strong>${esc(res.nextCycleBaseAmountFormatted)}</strong></div>
      <div class="summary-row"><span>剩余 ${res.remainingDays} 天折算差额</span><strong>${esc(res.dueTodayFormatted)}</strong></div>
      <div class="summary-total"><span>立即支付</span><span class="amount">${esc(res.dueTodayFormatted)}</span></div>`
    $('#upgrade-error').textContent = ''
  } catch (e) {
    $('#upgrade-error').textContent = e.message
  }
}

async function confirmUpgrade() {
  const btn = $('[data-action="confirm-upgrade"]')
  const newPlan = $('#upgrade-plan').value
  try {
    setBusy(btn, true, '升级中…')
    await api('upgrade-plan', {
      email: state.email, sessionToken: state.token, subscriptionId: state.upgradeSubId, newPlan,
    })
    $('#upgrade-modal').classList.add('is-hidden')
    toast('升级成功')
    await loadDashboard()
  } catch (e) {
    $('#upgrade-error').textContent = e.message
  } finally {
    setBusy(btn, false)
  }
}

/* ---------------- 绑定 ---------------- */

$('#send-otp').addEventListener('click', sendLoginOtp)
$('#auth-code').addEventListener('keydown', (e) => { if (e.key === 'Enter') login() })
$('#auth-form').addEventListener('submit', (e) => { e.preventDefault(); login() })

$('#device-form').addEventListener('submit', async (e) => {
  e.preventDefault()
  const name = $('#device-name').value.trim()
  if (!name) { toast('先给这台 Mac 起个名字'); return }
  await withReload(
    () => api('update-devices', { email: state.email, sessionToken: state.token, deviceName: name }),
    '设备已注册',
  )
  $('#device-name').value = ''
})

$('#feedback-form').addEventListener('submit', async (e) => {
  e.preventDefault()
  const title = $('#fb-title').value.trim()
  const comments = $('#fb-comments').value.trim()
  if (!title) { toast('请填写反馈标题'); return }
  try {
    const res = await api('submit-priority-feedback', { email: state.email, sessionToken: state.token, title, comments })
    $('#fb-result').textContent = `已提交，工单 #${res.issueNumber}`
    $('#fb-title').value = ''
    $('#fb-comments').value = ''
    await loadDashboard()
  } catch (err) {
    toast(err.message)
  }
})

$('#upgrade-plan').addEventListener('change', previewUpgrade)

document.addEventListener('click', async (e) => {
  const btn = e.target.closest('[data-action]')
  if (!btn) return
  const action = btn.dataset.action
  const deviceId = btn.dataset.device
  const pmId = btn.dataset.pm
  const subId = btn.dataset.sub

  if (action === 'copy-license') {
    const ok = await copyText(state.data?.licenseKey || '')
    toast(ok ? '许可证已复制' : '复制失败，请手动选择')
  } else if (action === 'rotate-license') {
    if (!window.confirm('重新生成后旧许可证立即失效，确定继续？')) return
    await withReload(
      () => api('regenerate-license-key', { email: state.email, sessionToken: state.token }),
      '许可证已更新',
    )
  } else if (action === 'deregister') {
    if (!window.confirm('解绑后该设备将失去授权，确定继续？')) return
    await withReload(
      () => api('portal-deregister-device', { email: state.email, sessionToken: state.token, deviceId }),
      '设备已解绑',
    )
  } else if (action === 'delete-revoked') {
    await withReload(
      () => api('delete-revoked-device', { email: state.email, sessionToken: state.token, deviceId }),
      '记录已删除',
    )
  } else if (action === 'add-pm') {
    await withReload(
      () => api('add-payment-method', { email: state.email, sessionToken: state.token }),
      '已添加模拟支付方式',
    )
  } else if (action === 'set-default-pm') {
    await withReload(
      () => api('set-default-payment-method', { email: state.email, sessionToken: state.token, paymentMethodId: pmId }),
      '默认支付方式已更新',
    )
  } else if (action === 'delete-pm') {
    await withReload(
      () => api('delete-payment-method', { email: state.email, sessionToken: state.token, paymentMethodId: pmId }),
      '支付方式已删除',
    )
  } else if (action === 'cancel-sub') {
    openCancel(subId, btn.dataset.plan || '当前订阅')
  } else if (action === 'send-cancel-otp') {
    await sendCancelOtp()
  } else if (action === 'close-cancel') {
    closeCancel()
  } else if (action === 'confirm-cancel') {
    await confirmCancel()
  } else if (action === 'preview-upgrade') {
    await openUpgrade(subId)
  } else if (action === 'close-upgrade') {
    $('#upgrade-modal').classList.add('is-hidden')
  } else if (action === 'confirm-upgrade') {
    await confirmUpgrade()
  } else if (action === 'logout') {
    clearSession()
    showAuth('已退出登录')
    $('#auth-email').value = ''
    $('#auth-code').value = ''
    $('#auth-code-step').classList.add('is-hidden')
    $('#auth-code-step-btn').classList.add('is-hidden')
  }
})

document.querySelectorAll('[data-year]').forEach((el) => { el.textContent = '2026' })

// 启动：有会话就直进面板，否则展示登录
if (state.email && state.token) {
  loadDashboard().catch(() => {
    clearSession()
    showAuth('登录状态已过期，请重新验证邮箱')
  })
} else {
  showAuth()
  $('#auth-email').value = state.email
}
