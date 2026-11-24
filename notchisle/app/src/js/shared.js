// 三页共享：主题、光标、聚光灯、平滑滚动、入场动效
import { initTheme } from './theme.js'
import { initCursor } from './cursor.js'
import { initSpotlight } from './background.js'
import { initSmoothScroll } from './smooth-scroll.js'
import { initReveal } from './reveal.js'

export function bootShared() {
  document.documentElement.classList.remove('no-js')
  initTheme()
  initCursor()
  initSpotlight()
  const lenis = initSmoothScroll()
  // 等字体/布局稳定后刷新一次触发点
  requestAnimationFrame(() => initReveal())
  return lenis
}
