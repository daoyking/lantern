// 首页入口
import '../styles/main.css'
import { bootShared } from './shared.js'
import { initDock } from './dock.js'
import { initSlotDrum } from './slot-drum.js'

const lenis = bootShared()
initDock(lenis)
initSlotDrum()

// 年份占位（© 2026 为硬要求，同时自动兜底）
document.querySelectorAll('[data-year]').forEach((el) => {
  el.textContent = '2026'
})
