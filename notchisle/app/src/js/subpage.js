// FAQ / 隐私政策页入口（无 dock 与跑马灯）
import '../styles/main.css'
import { bootShared } from './shared.js'

bootShared()

// FAQ：同一时间只展开一个手风琴（details 互斥）
document.querySelectorAll('.faq-list').forEach((list) => {
  list.querySelectorAll('details').forEach((detail) => {
    detail.addEventListener('toggle', () => {
      if (detail.open) {
        list.querySelectorAll('details[open]').forEach((other) => {
          if (other !== detail) other.open = false
        })
      }
    })
  })
})

document.querySelectorAll('[data-year]').forEach((el) => {
  el.textContent = '2026'
})
