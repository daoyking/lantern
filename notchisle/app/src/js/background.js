// 点阵网格背景 + 鼠标聚光灯
export function initSpotlight() {
  const spotlight = document.getElementById('dot-spotlight')
  if (!spotlight) return

  let raf = 0
  window.addEventListener('mousemove', (e) => {
    if (raf) return
    raf = requestAnimationFrame(() => {
      raf = 0
      const x = (e.clientX / window.innerWidth) * 100
      const y = (e.clientY / window.innerHeight) * 100
      spotlight.style.setProperty('--mx', `${x}%`)
      spotlight.style.setProperty('--my', `${y}%`)
    })
  }, { passive: true })
}
