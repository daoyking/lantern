// slot-drum 老虎机式功能名跑马灯
// 节奏（结构参考参数，见 MECHANICS.md）：
//   加速段（前 6 格）650 - idx*60 ms → 次加速段（6-22 格）290 - (idx-6)*16 ms
//   匀速段 35ms → 末 12 格幂函数减速 35 + pow(12-remaining, 2.3) * 2.5
import { gsap } from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'

gsap.registerPlugin(ScrollTrigger)

const ITEM_HEIGHT = 90

// 原创中文动作短语（clean-room，非原站英文文案）
const ACTIONS = [
  '整理杂乱的下载文件夹', '一键去除照片背景', '汇总浏览器所有标签页',
  '把灵感追加进便签', '清理重复的旧文件', '代发一封紧急邮件',
  '把 HEIC 照片批量转成 PNG', '给旅行照片统一重命名', '同步全家的日程安排',
  '优化重复的工作流', '自动生成会议纪要', '清掉缓存与垃圾文件',
  '记账并核对月度预算', '把视频片段转成 GIF', '起草邮件的快速回复',
  '翻译整份 PDF 文档', '压缩过大的 PDF', '从截图里提取文字',
  '发出聚会邀请通知', '找回丢失的文档', '裁剪适配社媒的图片',
  '设定自动提醒事项', '生成一周三餐计划', '定时发布社媒动态',
  '归档报税所需票据', '协助解一道数学题', '监测家庭网络速度',
  '批量解压压缩包', '协助剪辑短视频', '用手机扫描纸质文档',
  '清空收件箱垃圾邮件', '生成旅行行程单', '跟踪快递物流状态',
  '把音频转成 MP3', '生成一本书的摘要', '换算货币与计量单位',
  '用冰箱食材生成菜谱', '整理数字相册', '专注时段静音通知',
  '新建一份 Word 文档', '配置智能家居场景', '自动排版电子表格',
  '全盘找回失踪文件', '搭建 3D 模型草稿', '无缝融入你的工作流',
]

function stepDelay(idx, total) {
  if (idx < 6) return 650 - idx * 60
  if (idx < 22) return 290 - (idx - 6) * 16
  if (idx < total - 12) return 35
  const remaining = total - idx
  const decelFactor = 12 - remaining
  return 35 + Math.pow(decelFactor, 2.3) * 2.5
}

export function initSlotDrum() {
  const stage = document.getElementById('matrix-wall')
  const strip = document.getElementById('slot-reel-strip')
  const reel = document.getElementById('slot-reel')
  const matrix = document.getElementById('apps-matrix')
  if (!stage || !strip || !reel || !matrix) return

  strip.innerHTML = ACTIONS.map(
    (text, i) => `<div class="slot-item ${i === 0 ? 'is-active' : i === 1 ? 'is-adjacent' : ''}" data-index="${i}">${text}</div>`,
  ).join('')

  const items = strip.querySelectorAll('.slot-item')
  let running = false
  let timer = null
  let finished = false

  function markItems(currentIdx) {
    items.forEach((item, idx) => {
      item.classList.remove('is-active', 'is-adjacent')
      if (idx === currentIdx) item.classList.add('is-active')
      else if (idx === currentIdx - 1 || idx === currentIdx + 1) item.classList.add('is-adjacent')
    })
  }

  function runDrum() {
    if (running) return
    running = true
    let idx = 0
    const total = ACTIONS.length

    const step = () => {
      idx += 1
      markItems(idx)
      const delay = stepDelay(idx, total)
      gsap.to(strip, {
        y: ITEM_HEIGHT - idx * ITEM_HEIGHT,
        duration: Math.max(0.025, (delay / 1000) * 0.75),
        ease: delay > 120 ? 'back.out(1.4)' : 'none',
      })
      if (idx < total - 1) timer = setTimeout(step, delay)
      else {
        finished = true
        // 停靠后淡入应用矩阵墙
        setTimeout(showMatrix, 650)
      }
    }
    timer = setTimeout(step, 500)
  }

  function showMatrix() {
    gsap.to(reel, { opacity: 0, duration: 0.7, onComplete: () => (reel.style.display = 'none') })
    gsap.fromTo(
      matrix,
      { opacity: 0, scale: 0.96 },
      { opacity: 1, scale: 1, duration: 0.8, ease: 'power2.out', onStart: () => matrix.classList.add('is-shown') },
    )
    // 两列反向缓慢流动
    gsap.fromTo('.app-column.col-up', { y: 0 }, { y: -26, duration: 3.2, ease: 'none', yoyo: true, repeat: -1 })
    gsap.fromTo('.app-column.col-down', { y: -26 }, { y: 0, duration: 3.2, ease: 'none', yoyo: true, repeat: -1 })
  }

  function resetDrum() {
    running = false
    clearTimeout(timer)
    if (!finished) {
      gsap.set(strip, { y: ITEM_HEIGHT })
      markItems(0)
    }
  }

  ScrollTrigger.create({
    trigger: stage,
    start: 'top 70%',
    onEnter: runDrum,
    onLeaveBack: resetDrum,
  })
}
