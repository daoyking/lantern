// GSAP ScrollTrigger 区块入场动效（文本上浮去模糊 / 演示块缩放滑入）
import { gsap } from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'

gsap.registerPlugin(ScrollTrigger)

export function initReveal() {
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches
  if (reduced) return

  gsap.utils.toArray('[data-reveal="copy"]').forEach((el) => {
    gsap.fromTo(
      el,
      { opacity: 0, y: 50, filter: 'blur(8px)' },
      {
        opacity: 1,
        y: 0,
        filter: 'blur(0px)',
        duration: 1.2,
        ease: 'power3.out',
        scrollTrigger: {
          trigger: el,
          start: 'top 85%',
          toggleActions: 'play none none reverse',
        },
      },
    )
  })

  gsap.utils.toArray('[data-reveal="visual"]').forEach((el, i) => {
    const fromX = i % 2 === 0 ? 40 : -40
    gsap.fromTo(
      el,
      { opacity: 0, scale: 0.88, x: fromX, filter: 'brightness(0.7)' },
      {
        opacity: 1,
        scale: 1,
        x: 0,
        filter: 'brightness(1)',
        duration: 1.2,
        ease: 'power3.out',
        scrollTrigger: {
          trigger: el,
          start: 'top 72%',
          toggleActions: 'play none none reverse',
        },
      },
    )
  })

  // Hero 元素依次上浮
  gsap.utils.toArray('[data-hero]').forEach((el, i) => {
    gsap.fromTo(
      el,
      { opacity: 0, y: 36, filter: 'blur(6px)' },
      { opacity: 1, y: 0, filter: 'blur(0px)', duration: 1, delay: 0.12 * i, ease: 'power3.out' },
    )
  })

  window.addEventListener('load', () => ScrollTrigger.refresh())
}
