// 自定义光标：rAF 平滑跟随光点 + hover 态变化（仅精细指针设备）
const HOVER_SELECTOR = 'a, button, summary, label, input, .dock-pill, .app-card, .more-item, .faq-item'

export function initCursor() {
  if (!window.matchMedia('(pointer: fine)').matches) return

  const cursor = document.getElementById('custom-cursor')
  if (!cursor) return

  const mouse = { x: -100, y: -100 }
  const pos = { x: -100, y: -100 }
  let visible = false

  window.addEventListener('mousemove', (e) => {
    mouse.x = e.clientX
    mouse.y = e.clientY
    if (!visible) {
      visible = true
      cursor.classList.add('is-visible')
    }
  }, { passive: true })

  window.addEventListener('mouseout', (e) => {
    if (!e.relatedTarget) {
      visible = false
      cursor.classList.remove('is-visible')
    }
  })

  window.addEventListener('mousedown', () => cursor.classList.add('is-down'))
  window.addEventListener('mouseup', () => cursor.classList.remove('is-down'))

  document.addEventListener('mouseover', (e) => {
    cursor.classList.toggle('is-hover', Boolean(e.target.closest(HOVER_SELECTOR)))
  })

  const tick = () => {
    // 指数平滑，产生轻微拖尾手感
    pos.x += (mouse.x - pos.x) * 0.22
    pos.y += (mouse.y - pos.y) * 0.22
    cursor.style.transform = `translate3d(${pos.x}px, ${pos.y}px, 0)`
    requestAnimationFrame(tick)
  }
  requestAnimationFrame(tick)
}
