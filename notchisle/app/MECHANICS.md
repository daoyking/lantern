# 灵屿 NotchIsle · 交互参数底稿（M1）

> Clean-room：以下数值仅作为"行为节奏"的结构参考，来自对参考站 `script.js` 行为模式的阅读；
> 本站全部代码与文案均为原创实现，不复制原站源码。品牌、文案、SVG 均为自有。

## 1. 平滑滚动（Lenis）
- lerp（插值系数）：0.085
- wheelMultiplier：1.0，smoothWheel：true，垂直方向
- Lenis 的 scroll 事件接入 ScrollTrigger.update；gsap.ticker.lagSmoothing(0)
- 锚点点击：lenis.scrollTo(target, { offset: -20, duration: 1.2 })
- 来源：参考站 script.js Lenis 初始化段（结构参考，参数沿用其手感）

## 2. slot-drum 老虎机跑马灯（本站在"应用矩阵墙"区块实现）
- 单格高度 ITEM_HEIGHT：90px
- 起步延迟序列（加速段，前 6 格）：delay = 650 - idx*60（ms）
- 次加速段（第 6–22 格）：delay = 290 - (idx-6)*16（ms）
- 匀速段：35ms
- 减速段（末 12 格）：decelFactor = 12 - remaining；delay = 35 + pow(decelFactor, 2.3) * 2.5
- 每格 GSAP 位移时长：max(0.025, delay/1000 * 0.75)
- delay > 120ms 时缓动 back.out(1.4)，否则 none
- 首次触发前等待 500ms；滚出区块时复位 y=90
- 来源：参考站 runSlotDrumEngine（结构参考；幂函数 2.3 次方为其标志性手感，予以保留）

## 3. 底部磁性 dock 导航
- 显示时机：滚过第二个大区块后出现（ScrollTrigger：start bottom 85% → 末段 CTA top 95%）
- 当前区块判定：scrollPos = window.scrollY + innerHeight/3；落在 [offsetTop, offsetTop+height) 即高亮
- 毛玻璃胶囊、横向滚动、点击平滑滚动
- 来源：参考站 updateActiveDock / section-dock（结构参考）

## 4. 区块入场动效（GSAP ScrollTrigger）
- 文本块：from {opacity:0, y:50, blur(8px)} → 正常，duration 1.2，power3.out，start "top 85%"，toggleActions play none none reverse
- 演示块：from {opacity:0, scale:.88, x:±40, brightness(.7)} → 正常，start "top 70%"
- 来源：参考站 featureSections 入场段（结构参考）

## 5. 三主题 token（按用户硬性要求给定，非推断）
- dark（默认）：底 #000；卡片 rgba(18,18,24,.65)；accent 渐变 #60a5fa→#a855f7→#ec4899；文字 #f8fafc/#94a3b8
- purple：底 #080612；accent 纯色 #c084fc；渐变 #38bdf8→#c084fc→#f472b6
- light：底 #f8fafc；深灰文字 #0f172a/#475569；白玻璃卡片
- localStorage key：notchisle-theme；header 三选一控件；logo 随主题换色（currentColor 驱动）

## 6. 自定义光标
- 跟随光点：rAF 平滑跟随鼠标；hover 可交互元素时放大/变色
- 进入页面默认隐藏系统光点替代层（仅在精细指针设备启用，触摸设备禁用）
- 来源：参考站 custom-cursor 思路（结构参考；实现原创）

## 7. 点阵网格背景 + 鼠标聚光灯
- 固定层点阵（radial-gradient 平铺），聚光灯层以鼠标位置为中心径向渐变遮罩
- 来源：参考站 dot-container/dot-spotlight 思路（结构参考）

## 估算/占位项
- GitHub stars / 下载量：M1 无后端，使用占位数字（0 / 静态占位），M2 再接真实 API —— estimated placeholder
- 联系邮箱：privacy 占位 `hello@notchisle.app`（占位，待真实域名确认）—— estimated placeholder
- 所有功能演示均为 CSS/SVG/GSAP 重绘的拟态 UI，非真实截图、无视频
