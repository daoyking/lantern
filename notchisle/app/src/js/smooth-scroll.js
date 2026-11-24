// Lenis 平滑滚动，并与 GSAP ScrollTrigger、ticker 打通
import Lenis from 'lenis'
import { gsap } from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'

gsap.registerPlugin(ScrollTrigger)

let lenisInstance = null

export function initSmoothScroll() {
  const lenis = new Lenis({
    lerp: 0.085,
    wheelMultiplier: 1.0,
    smoothWheel: true,
    orientation: 'vertical',
  })
  lenisInstance = lenis

  lenis.on('scroll', ScrollTrigger.update)
  gsap.ticker.add((time) => lenis.raf(time * 1000))
  gsap.ticker.lagSmoothing(0)

  return lenis
}

export function scrollToTarget(target, lenis = lenisInstance) {
  const el = typeof target === 'string' ? document.querySelector(target) : target
  if (!el) return
  if (lenis) {
    lenis.scrollTo(el, { offset: -20, duration: 1.2 })
  } else {
    el.scrollIntoView({ behavior: 'smooth' })
  }
}
