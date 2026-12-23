# Sapphire 3.6 外壳测绘（AX 实测）

> 方法：`/Applications/Sapphire.app`（`com.cshariq.sapphire` 3.6）运行态，用 Accessibility（AXUIElement）逐屏读取窗口树 + 元素框（点击坐标、控件尺寸）。
> 截图不可用（Screen Recording 被系统拒绝），因此**颜色/圆角/阴影/字体磅值未直接测得**，标注为「未测」。
> 原始证据：`/tmp/survey/ax-*.txt`（概览/通用/外观/小组件/实时活动/认证/锁屏/通知/账户/音乐/notch-panel）。

## 1. 窗口与栅格

| 项 | 实测 |
|---|---|
| 设置窗口 | 950 × 949，左上角 (281,33)，圆角窗口（fullSizeContentView），可缩放/缩放按钮在左上 (289,41)(312,41)(335,41) |
| 侧边栏 | 宽 250（x 281–531），内容从 y=194 起，滚动条 19pt 宽贴右边 |
| 搜索框 | 放大镜 (306,89) 12×13；输入框 (328,88) 178×16 |
| 账户按钮 | (293,126) 226×58（头像 + 姓名 + 套餐） |
| 内容区 | x 531–1231，内边距左 25 → 内容起点 x=556，内容宽 650（至 1206） |
| 退出按钮 | (293,934) 68×30，固定左下 |
| 标题 | 页面标题基线 y=58，字高 31（≈26pt semibold）；双行标题高 38（如「窗口分区与窗口方案」273×38） |
| 副标题 | y=93–125，高 13–16，灰色（≈13pt） |
| 分组标题 | y 递增 40–70，高 16（≈13pt semibold，灰色大写感） |
| 行标题 | x=572，高 17（≈15pt medium） |
| 行说明 | x=572，y=行标题+19，高 13（≈11–12pt，次级色），最多约 500pt 宽 |
| 右侧控件列 | 开关 (1136, y) 54×24；小开关 (1095,y) 54×24；滑块右端 1132；下拉 264×24 或 99×24 |
| 行距 | 单行说明行 ≈55pt 一档；双行说明 ≈65pt；分组间 ≈60–70pt |

## 2. 控件库（实测尺寸）

| 控件 | 尺寸/表现 |
|---|---|
| 开关（Toggle） | 54 × 24，右对齐 x=1136（部分页 x=1132/1095） |
| 分段单选（RadioGroup） | 每段 63×24（5 段：轻快/流畅/弹性/舒缓/自定义）或 101×24（全屏时：全部显示/隐藏持续活动/隐藏所选活动/全部隐藏）；选中段带底色 |
| 滑块（Slider） | 高 16，宽 498–618；右侧数值文本 + 「s」单位（如 0.45s） |
| 数字步进 | 文本框 62×24 + 上下微调 8×5 两个小按钮 + 单位「pt」 |
| 下拉（PopUp） | 264×24（App 语言）或 99×24（OCR 语言）或 138×24（默认音乐应用） |
| 文本链接按钮 | 24 高圆角胶囊（如「通过私有 API 登录」129×24、「打开账户设置」101×24） |
| 折叠三角 | 168×19（窗口分区快捷键） |
| 页签（音乐页） | 5 个 63×24 横向 radio，y=109：通用/播放器/功能/账户/歌词 |
| 权限行 | 图标 18×18 + 权限名 + 13pt 说明 + 右侧「已选择」勾 + ⓘ 按钮 |
| 锁定行 | 右侧 `lock.fill` 7×10；页内提示「需要 Sapphire Ultra / Pro」+「升级」按钮 77×24 |

## 3. 侧边栏信息架构（30+ 页）

```
[搜索设置]  [账户：JI、Jindy、Free Plan]
── 无标题组 ──
概览 · 通用 · 键盘快捷键 · 认证
Blip（锁定）
附近共享
连续互通（测试版）
── 刘海区域 ──
外观 · 小组件 · 实时活动 · App 活动（测试版） · 文件操作进度（测试版）
锁屏 · 通知 · 提示浮层
── 小组件与内容 ──
音乐 · 天气 · 日历 · 体育（锁定） · 财经（锁定） · 电池 · 音频 · 蓝牙
快捷指令 · 文件暂存架 · 便笺 · 剪贴板 · 镜子 · 保持唤醒
── 系统与工具 ──
系统增强 · 窗口分区 · Fractal Windows · … · 专注时段 · 应用锁 · 关于
```

页内二级页签示例（音乐）：通用 / 播放器 / 功能 / 账户 / 歌词。

## 4. 灵动岛（刘海）外壳

**展开态**（鼠标悬停刘海约 1s 后）：横向舞台，高约 137（y 47–137），左右铺满（x≈273–1316），四块并排：

| 区块 | 实测元素 |
|---|---|
| 音乐 | 专辑封面 23×38 @(334,50)；「打开 Apple Music」按钮 145×33 @(273,104) |
| 天气 | 气温 60×50 @(585,50)「11°」；风速 61×14；湿度 24×14；城市「武汉市」39×16 @(585,102)；体感「Fair」 |
| 日历 | 月份 48×28 @(771,54)「11月」；7 列 星期/日期（列距 ≈37–40，今日日期加粗放大 24×22） |
| 专注 | 状态按钮 285×90 @(1031,47)，副文案「90 分钟 · 今日 00:00 / 连续专注 0 天」 |

**刘海栏图标**（展开时贴menu bar，y≈0–31）：
左：齿轮(190) · 文件暂存架(223) · 便笺(257) · 剪贴板(292) · Blip(323) · 专注(348)
右：iPhone/蜂窝(1131 44×22) · 电量(1189 31×14，旁「80」) · 音量(1223 41×34) · Caffeinate(1263 30×29) · 置顶(1293 28×30) · 天气(1328)

**收起态**：刘海本体 189×32 pt（设置里可调「宽度 189 / 高度 32 pt」），无活动时可隐藏。

## 5. 关键页结构摘要

- **概览**：标题「概览」+ 副标题「询问任何设置、获取建议，或让 Sapphire 为你调整设置。」；「询问 Sapphire」卡片（Apple Intelligence 不可用时显示「这台 Mac 不支持 Apple 智能。」）；「试着问问」2×2 快捷问题按钮；「显示器」分组：显示刘海区域开关、刘海大小（宽/高 stepper）、无活动时隐藏、全屏时 4 段、隐藏刘海、隐藏歌词。
- **通用**：行为（悬停时展开、悬停延迟滑块、轻扫切换小组件、打开小组件时回弹、Caps Lock 锁光标）；语言（App 语言下拉）；系统（登录时启动、触感反馈、屏幕共享中隐藏、Google Analytics、轻扫隐藏、锁定时不展开）；小组件切换动画（淡入淡出/滑动/弹跳 3 复选 + 动画预设 5 段 + 高级自定义）；刘海栏项目（图标 + 名称 + 开关 + 拖移把手，含中央间隔、中央间隔宽度滑块+重置）。
- **外观**：显示器（内建显示器 + 显示刘海区域）、刘海大小、无活动时隐藏、全屏时 4 段、隐藏刘海、隐藏歌词。
- **小组件**：行为（记住上次打开的菜单、显示音乐小组件 3 段）、外观（显示小组件分隔线、忽略小组件空间限制）、小组件显示与顺序（音乐/天气/体育… 每行开关 + 拖移把手）。
- **实时活动**：通用行为（简洁专注文本、简洁电池、轻扫关闭、来源应用前台时隐藏、悬停保持紧凑、刘海旁显示其他活动 + 数量步进 2）；常驻活动（置顶图标 + 说明）。
- **认证**：标题「靠近与面容解锁」+「立即锁定屏幕」；「正在搜索…」状态；开发中警告；密码钥匙串行（更改/移除）；Face ID 开关；面容列表（Primary Face / 重新录入 / 删除 / 添加面容）；位置（所有位置/所选 Wi-Fi）；Confirm with a key press。
- **锁屏**：墙纸（锁定屏幕/桌面自定义开关）、暂停时显示音乐、「顶部信息小组件」分组。
- **通知**：开发中提示；启用通知；验证码（仅 OTP、复制按钮、自动复制）。
- **账户**：头像/姓名/Free Plan + 刷新/退出登录；页签 Overview / Billing Setup / Priority Feedback / Account；许可证密钥 `SPH-…` + 拷贝密钥。
- **音乐**：5 页签；媒体来源下拉「整个系统」；「显示以下应用的正在播放内容」应用清单（浏览器 + 其他应用，每行 28×28 图标 + 名称 + 54×24 开关）；默认音乐应用；点击实时活动打开详细小组件；显示音乐小组件 3 段；手势（左滑/右滑/反转/双指轻点/长按操作 + 6 个长按映射下拉）；所需权限（辅助功能 已选择）。

## 6. 文案语气（可直接借鉴的写法）

- 开关行 = 动作短语（「悬停时展开」「登录时启动」「锁定时不展开」），说明句 = 结果描述（「Mac 锁定时，禁止通过悬停、点击或轻扫展开刘海区域。」）。
- 危险/实验功能用「警告：…使用风险由你自行承担。」并在页顶放黄色警告图标。
- 锁定态：「需要 Sapphire Ultra」+「在“账户”中升级，即可解锁此设置页。」
- 空状态：灰字居中（「尚未配置按应用覆盖设置。」「尚未创建自定义布局。」）。

## 7. 未测项（需要截图权限或有图模型）

颜色（背景/卡片/强调色/分隔线）、圆角半径、阴影/材质（liquid glass 参数）、字体族与精确磅值、动画时长/缓动、图标风格（SF Symbols 权重）。

已知线索：二进制里出现的强调色候选 `#5B9EFF`（蓝）、`#BF7BFF`（紫）、`#5DEECA`（薄荷）、`#FF9F43`（橙）、`#FFD340`（黄）；App 使用 SF Symbols（齿轮/收件箱/备注/剪贴板/闪光/勿扰等）。

## 8. 与 NotchIsle 的对齐清单（实施顺序）

1. **设置窗口**：950×949、左栏 250、内容 650、右侧控件列 54×24 —— 建 `SettingsWindowView` + 组件库（Row/Toggle/Segmented/Slider/Stepper/PageHeader）。
2. **信息架构**：按上面侧边栏 4 组重排我们的 7 个 Tab，保留我们已有的功能页，锁定页以「本产品默认全解锁」处理（不显示付费锁）。
3. **刘海外壳**：展开态改为横向舞台（音乐/天气/日历/专注 4 块 + 刘海栏图标），替换现在的下拉列表式面板。
4. **文案与控件节奏**：行标题 15pt + 说明 12pt + 行距 55/65；分段控件 101×24。

## 9. 占位页补实（Phase 4 收尾）

原设置页里有 6 个只有一段说明文字的「敷衍页」，本轮全部用公开 API 或项目已有真实服务补实，不再堆假开关：

| 页面 | 真实数据源 | 说明 |
|---|---|---|
| App 活动 | `AppActivityService`（NSWorkspace.didActivateApplicationNotification） | 记录前台 App 切换/次数/时间，仅内存保存，退出即清空；无需辅助功能权限 |
| 文件操作进度 | `DownloadMonitorService`（已有） | 读 ~/Downloads 最近 24h 文件，标注进行中的 .download/.part，可打开/访达显示 |
| 连续互通 | `NearbyShareService`（已有，Bonjour 局域网） | 设备间接力文本；诚实说明 Apple Handoff 依赖 iCloud/私有框架，公开 API 做不到 |
| 镜子 | `MirrorService`（AVCaptureSession） | 前置摄像头实时预览 + 拍照存下载目录；权限拒绝时不伪造画面 |
| Fractal Windows | `WindowOverviewService`（CGWindowListCopyWindowInfo） | 真实窗口总览（所属 App/尺寸），点击切 App；不复制私有平铺引擎 |
| 应用锁 | `FaceIDService`（已有，Vision 本机核验） | 面板入口面容锁：录入/验证/删除档案；逐 App 加锁无公开 API，诚实降级 |

同时：

- 「保持唤醒」页原文案写「尚未接入」，实际 `KeepAwakeService`（IOPMAssertion）早已注册 —— 改为直接驱动 `FeatureRuntime.toggle(.keepAwake)` 的真实开关。
- 5 个原 stub（双击速度/光标大小/通知音/GPU 型号/端口控制）本就有真实系统动作：打开对应系统设置面板、试听提示音、读真实 GPU 型号。它们保持 `stub` 诚实标注（无公开写入 API，点击只是打开系统面板），但描述文案明确写出真实行为，不再让用户误以为是完全没做的空壳。
- `GPUInfoReader`（sysctl 快速回落 + system_profiler）与纯函数 `GPUInfoParser` 提供可读、可测的真实 GPU 型号读取；macOS 无公开 GPU 利用率 API，如实说明。
- `NotchIsleApp.swift` 的 `Settings placeholder (Phase 4)` 文案移除，Settings scene 直接承载真实 `SettingsWindowView`。

新增文件：`Services/{AppActivityService,MirrorService,WindowOverviewService,GPUInfoService}.swift`、`UI/Shell/SettingsLiveContent.swift`。
验证：`run-tests.sh` 1180 通过 / 0 失败；`build.sh` 退出码 0，产出 NotchIsle-0.2.0-8.dmg；安装后进程存活、无崩溃报告。

## 10. 灵动岛自定义项去伪存真（摆设控件接线）

用户核查"灵动岛能自定义什么"时发现外观页多个控件改了不生效。本轮把 6 处全部修好（先修错绑与写死控件，再合并开关与接透明度）：

| # | 问题 | 修复 |
|---|---|---|
| 5 | 通用页"悬停时展开"错绑 `$showAnimations`；"锁定时不展开"错绑废弃的 `$islandAnimation` | 前者改绑真开关 `$islandHoverExpand`；后者新增 `DefaultsKey.islandNoExpandWhenLocked`，`DynamicIslandService` 监听 `com.apple.screenIsLocked/Unlocked` 分布式通知，锁屏真实忽略悬停/点击并折叠面板 |
| 4 | 外观页"动画方式 淡入/滑动/弹跳"写死 `.constant(1)` | 新增 `IslandTransitionStyle`（fade/slide/bounce，各自 open/close Animation），`DefaultsKey.islandTransitionStyle` 持久化，`ShellSegmentedRow` 真绑定；展开/收起动画随之切换 |
| 2+3 | `showAnimations` / `islandAnimationEnabled` 两个开关语义重叠且都无消费点 | 合并为唯一开关 `showAnimations`：`DynamicIslandService.animationsEnabled` 与视图 `morphAnimation` 都读它，关闭时 `withAnimation(nil)` 直接跳变；删除重复的"岛屿动画"入口与废弃状态变量 |
| 1 | `panelOpacity` 滑块无任何消费点（背景写死 0.82） | `DynamicIslandFace` 读 `panelOpacity`，展开态背景改为 `0.82 * panelOpacity`；闭合态保持 0.95 纯黑不跟随，避免露出桌面破坏刘海错觉 |
| 6 | "面板不透明度/显示动画"在概览页与外观页重复 | 概览页外观卡改为"快速设置"（只留悬停/动画真开关），不透明度统一到外观页；概览页加指引 |

验证：`run-tests.sh` 1180/0；`build.sh` 退出码 0，产出 NotchIsle-0.2.0-9.dmg；安装后进程存活（PID 8515），近 3 分钟无崩溃报告。

## 11. 未展开态三层信息架构（A 方案：极简 / 情境化）

用户对 idle 态不满：一条黑条上平铺 8 个同等权重指标（时间/CPU/内存/天气/电量/网速/日期），中间还有 184pt 死空白，像活动监视器而非灵动岛。按 A 方案三层改造：

| 层 | 内容 | 规则 |
|---|---|---|
| 常驻层 | 时间（19pt semibold 主角，唯一视觉锚点）+ 天气（12.5pt 数值，去掉 9.5pt 小图标）+ 电量 | 封顶 3 项，默认极简 |
| 情境层 | CPU ≥80% / 内存 ≥85% / 网速 ≥100KB/s | 越界才浮现，正常态完全不占空间（阈值在 `DynamicIslandService.IslandAttention`，可测） |
| 活动层 | 计时器 / 专注 / 日程 / Gemini（音乐播放时走 hero 区，idle 不重复） | 一次最多一个焦点 chip，异常优先、活动次之 |

其他：
- 中间 184pt 让位改为按 `DynamicIslandService.hasHardwareNotch`（safeAreaInsets.top ≥ 24）判断——真刘海才预留，无刘海屏/外接屏改紧凑弹性间距。
- idle 去掉日期常驻（截图里 `12/…` 被截断很难看）；日期移入展开面板时钟下方，由设置页 showDate 控制。
- 时间/天气数值用 `.monospacedDigit()` 等宽，避免每秒刷新时 ideal 宽抖动触发 AppKit 约束循环崩溃。
- 设置页文案同步新行为：CPU/内存/网络描述改为"超过阈值时才浮现"，日期描述改为"展开面板显示"。

新增测试：阈值常量断言（1187/0）；`build.sh` 退出码 0，产出 NotchIsle-0.2.0-10.dmg；安装后进程存活（PID 63073），近 3 分钟无崩溃报告。安装版 md5 与构建版不同是 install 脚本 `codesign --deep --sign -` 重签名所致，identifier 一致。

## 12. 刘海分支双态测试（有刘海 / 无刘海）

用户要求"再测一遍有刘海和没刘海两种情况"。一台机器只有一种屏幕，无法同时真实渲染两种形态，于是把判断抽成可注入纯函数，覆盖有刘海 / 无刘海 / 边界三种输入：

- `DynamicIslandService.hasNotch(safeAreaTop:)`：`safeTop >= 24` 判有刘海
- `DynamicIslandService.idleCentreGap(safeAreaTop:)`：有刘海返回 184pt（给硬件凹槽让位），无刘海返回 8pt（紧凑居中）
- 视图两个分支统一读 `idleCentreGap`，与测试共用同一套逻辑，杜绝"测的和跑的不一致"

测试断言（新增 8 条）：
- 无刘海：safeTop=0/23 → 无刘海、留白 8pt
- 有刘海：safeTop=24/32/38 → 有刘海、留白 184pt
- 边界：23↔24 正确切换 8↔184

实测：当前主屏 CQ27G40E（外接屏，safeTop=0）真实跑通无刘海紧凑分支，安装后进程存活（PID 84558）、无崩溃报告；有刘海分支由纯函数覆盖。run-tests 1195/0；build 0，产出 NotchIsle-0.2.0-11.dmg。

## 13. 去重：时间 / 电量不再常驻 idle 刘海

用户指出 idle 展示时间、电量与 macOS 菜单栏重复，很奇怪。核对 Sapphire 参照原文：收起态「无活动时可隐藏」；电量/音量/天气只在**展开后**的刘海图标栏（本质属于 menu bar 一部分），从不在 idle 常驻。确认是我的方向错误——上轮把时间放大到 19pt 当主角等于把菜单栏信息搬进刘海还放大。

改动：
- idleWing 移除常驻时间（`showTime` 在 view 中已无引用）与常驻电量胶囊
- 设置页删除「时间」开关；「电量」开关描述改为「展开面板与刘海栏显示电量（菜单栏也有，不常驻刘海）」
- idle 现在只展示**菜单栏没有、一瞥即得**的独有信息：天气温度（常驻）+ CPU/内存/网速越界（情境）+ 活动 chip（日程/专注/计时器）
- 时间保留在展开面板 hero 时钟（`clockHero`，无条件显示）；电量保留在展开态 chipRow 与 icon 栏
- `DefaultsKey.islandShowTime` 当时暂留兼容；随后在第 14 节彻底清除

实机截图验证（外接屏 2560×1440）：重启后 idle 左翼为日程活动 chip「00:00 冬至」、右翼为天气「7°」，时间/电量无重复。run-tests 1195/0，build 0，产出 NotchIsle-0.2.0-12.dmg，安装后进程存活（PID 2550）无崩溃。

## 14. 彻底清除时间开关的 feature 注册

用户要求「菜单里的时间开关也彻底去掉，清一轮 feature 注册」。上一轮暂留的 `dynamicIslandShowTime` 现已全链路删除，不留兼容残留：

- `AppDelegate.swift`：移除 `AppFeature.dynamicIslandShowTime` 的 feature 注册项（菜单不再生成该开关）
- `AppFeature.swift`：删除 case、`.dynamicIsland` 组归属、name / desc 本地化 key
- `FeatureCatalog.swift`：删除对应 `FeatureMetadata`
- `DefaultsKey.swift`：删除 `islandShowTime` 键
- `SettingsWindowView.swift`：删除残留的 `@AppStorage showTime`
- `Resources/zh-Hans.lproj/Localizable.strings`：删除 `feature.dynamicIslandShowTime.name/desc`
- `Tests/main.swift` 与 `Tests/NotchIsleTests/LanternTests.swift`：移除时间槽相关断言与默认值恢复代码

全项目源码/测试/资源零残留，`plutil -lint` 通过；无 `AppFeature(rawValue:)` 反解，删除枚举 case 不影响旧配置解析。run-tests 1182/0（减少的 13 条为已删除的时间槽断言），build 0，产出 NotchIsle-0.2.0-13.dmg；完全重启后进程存活（PID 9560），近 3 分钟无崩溃报告。

## 15. P0：补齐 5 个「功能已有、设置页为空」的页面

设置窗口 35 页中原有 9 个占位页，其中 5 个对应的功能已在菜单真实实现，只是设置页缺 UI。本轮全部接线，设置页实装覆盖率由 26/35 提升至 31/35：

| 页面 | 绑定服务 | 真实内容 |
|---|---|---|
| 认证 `auth` | `Permissions.shared` / `FaceIDService.shared` | 6 项系统 TCC 权限状态与请求入口；面容档案、上次核验时间、录入/验证/删除 |
| 附近共享 `nearby` | `NearbyShareService.shared` | 本机名、ECDH P-256 + AES-GCM 加密说明、在线设备、待确认传输接受/拒绝、发送文本、最近收到、错误 |
| 锁屏 `lockscreen` | `LockScreenWidgetsService.shared` | 开关、覆盖层状态、最近一次 CPU/MEM/NET/BAT 采样、公开 API 子集边界说明 |
| 音频 `audio` | `SoundMixerService` / `PerAppAudioService.shared` / `SystemSoundsService.shared` | 主音量滑块与静音、默认输入设备选择、逐 App 静音、12 个系统提示音试听、系统声音设置入口 |
| 蓝牙 `bluetooth` | `BluetoothRadarService.shared` | 开关、适配器状态、重新扫描、附近广播设备 RSSI 列表、macOS 27 API 边界说明 |

配套改动：

- `FeatureRuntime.swift`：新增 `service(for:)` 只读访问器，让设置页复用运行时已注册的服务实例（避免新建实例导致状态不同步，尤其 `SoundMixerService` 有三个按 feature 实例化的对象）
- `SettingsP0Content.swift`：新增 5 个视图，统一通过 `shellRuntimeBinding(_:)` 走 `FeatureRuntime.toggle`，保证权限门槛与服务生命周期一致
- `SettingsWindowView.swift`：`pageContent` 接入 5 个新视图；剩余 4 个占位页（`shortcuts` / `hud` / `quickCommands` / `enhance`）改为针对性说明文案
- `build.sh`：源文件清单加入 `SettingsP0Content.swift`

验证：run-tests 1182/0，build 0，产出 `NotchIsle-0.2.0-14.dmg`；安装后完全重启，进程存活（PID 89549），近 3 分钟无崩溃报告。

## 16. 清理重复注册 + 全量 @AppStorage 消费点审计

对全项目 `@AppStorage` 声明、`DefaultsKey` 键与 `runtime.register` 做逐项闭环审计。

### 16.1 重复注册清理

- `AppDelegate.swift`：删除 `.processKiller` / `.fileShredder` 在前段无 binding 的注册（后段带 binding 的注册有效），另删掉 `.geminiScreenFrames` 在槽位循环中的重复项。全项目注册数与唯一 feature 数一致，零重复。

### 16.2 审计发现的失效项与修复

| 问题 | 修复 |
|---|---|
| `clipboardMaxItems` 只写 UserDefaults，`ClipboardService.maxHistorySize` 硬编码 50 | `ClipboardService.maxHistorySize` 改为读取键（5...200 范围校验，默认 50），`restoreHistory` 按上限截断并回写 |
| `monitorRefreshInterval` 只写 UserDefaults，`DynamicIslandService` 定时 1s 写死 | 新增 `monitorRefreshInterval` 静态属性（1...10 秒，默认 1s），0.25s 心跳按到达间隔才采样 |
| `clipboardSyncEnabled` 孤儿键，无任何消费者 | 从 `DefaultsKey` 删除；「跨设备同步」开关改绑 `shellRuntimeBinding(.syncClipboardAcrossDevices)`（真实 iCloud KVS 服务）并修正说明文案 |
| `islandShowDate` 无消费者（日期硬显示） | `DynamicIslandView` 中日期文本受 `showDate` 条件控制，与小组件页开关闭环 |
| 5 个功能开关（`clipboardHistory` / `focusMode` / `windowSnap` / `notesCapture` / `fileShelf`）及 `SettingsLiveContent` 的 `nearbyShare` / `faceID` 仅写 `featureEnabledKey(...)`，不驱动服务启停 | 全部改绑 `shellRuntimeBinding(_:)`（移到 `ShellComponents.swift` 供两个视图文件共用），走 `FeatureRuntime.toggle`，保留权限门槛与服务生命周期；删除 `LiveContinuityContent.onAppear` 的重复 `try? nearby.start()` |
| `OnboardingView.hasOnboarded` 声明后零使用 | 删除死声明 |
| 默认值与运行时不一致（`clipboardMaxItems=30`、`monitorInterval=2`、`showBattery=false`、`showCPU=false`） | 统一为 50 / 1 / true / true（与 `DynamicIslandView`、`DynamicIslandService.slotEnabled`、`ClipboardService` 一致） |

审计终态：全项目 `@AppStorage` 声明 0 个零使用变量，所有 `DefaultsKey` 均有真实消费者或已删除。

验证：run-tests 1182/0，build 0，产出 `NotchIsle-0.2.0-15.dmg`；安装后完全重启，进程存活（PID 23267），近 5 分钟无崩溃报告。
