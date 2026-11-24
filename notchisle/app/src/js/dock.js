// 底部磁性 dock：滚动联动高亮当前区块 + 点击平滑滚动 + 滚过第二区块后出现
import { ScrollTrigger } from 'gsap/ScrollTrigger'
import { scrollToTarget } from './smooth-scroll.js'

export function initDock(lenis) {
  const dock = document.getElementById('section-dock')
  if (!dock) return

  const pills = Array.from(dock.querySelectorAll('.dock-pill'))
  const tracked = pills
    .map((p) => document.getElementById(p.dataset.section))
    .filter(Boolean)

  // 当前区块判定：视口三分之一处落在哪个 section 内
  function updateActive() {
    const probe = window.scrollY + window.innerHeight / 3
    let current = tracked[0]
    for (const section of tracked) {
      if (probe >= section.offsetTop && probe < section.offsetTop + section.offsetHeight) {
        current = section
      }
    }
    pills.forEach((pill) => {
      pill.classList.toggle('is-active', pill.dataset.section === current?.id)
    })
  }
  window.addEventListener('scroll', updateActive, { passive: true })
  updateActive()

  pills.forEach((pill) => {
    pill.addEventListener('click', (e) => {
      e.preventDefault()
      scrollToTarget(pill.getAttribute('href'), lenis)
    })
  })

  // 显隐：进入应用矩阵墙后出现，回到 hero 附近隐藏
  const showAfter = document.getElementById('matrix-wall') || tracked[1]
  const hideBefore = document.getElementById('final-cta')
  if (showAfter && hideBefore) {
    ScrollTrigger.create({
      trigger: showAfter,
      start: 'bottom 85%',
      endTrigger: hideBefore,
      end: 'top 95%',
      onEnter: () => dock.classList.add('is-visible'),
      onLeave: () => dock.classList.remove('is-visible'),
      onEnterBack: () => dock.classList.add('is-visible'),
      onLeaveBack: () => dock.classList.remove('is-visible'),
    })
  } else {
    dock.classList.add('is-visible')
  }
}
