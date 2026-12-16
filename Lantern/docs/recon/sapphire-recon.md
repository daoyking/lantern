# Sapphire 3.7 功能 / 图标逆向对照表

> 数据来源：本机 `/Applications/Sapphire.app` v3.7，`Localizable.strings`（zh-Hans 5573 键 / en 5559 键）+ `Assets.car`（27 renditions）。
> 提取方式：rea 6.3.0 的 artifact 层命令（`decode-interface-builder` / `inspect-asset-catalog`）+ `plutil` / `assetutil`。
> 说明：Sapphire UI 全部由 SwiftUI 代码绘制，nib 里只有 8 个标准 MainMenu 对象——**功能实现无法从资源文件直接拿到，只能拿到功能清单和视觉素材**。

## 一、45 个功能模块（来自 `settings.search.keywords.*`）

| 模块 | 中文名 | Lantern 对应 | 优先级 |
|---|---|---|---|
| `about` | About | — | P2 |
| `appActivities` | App 活动 | — | P1 |
| `appLock` | App Lock | appLock ✅ 已实现（选中 App + 触控ID/登录密码认证 + 切换/睡眠/闲置重锁） | P0 ✅ |
| `appearance` | Appearance | — | P2 |
| `apps` | Apps | — | P2 |
| `archives` | Archives & DMG | archives ✅ 已实现（B 方案：选归档→ditto/unzip/tar 真解压→逐文件真实进度；ZIP/tar/tar.gz/tar.bz2/tar.xz + 密码 ZIP + 完成移废纸篓。不含 RAR/7z/DMG 自动安装） | P1 ✅ |
| `audio` | Audio | volumeMixer / audioToggle / soundVolumeUp | 已有 |
| `battery` | Battery | batteryDisplay / islandShowBattery | 已有 |
| `bluetooth` | Bluetooth | — | P2 |
| `bluetoothUnlock` | Authentication | bluetoothUnlock ✅ 已实现（复用蓝牙雷达 RSSI + 信任设备靠近解锁面板；解锁 Lantern 面板而非 macOS 登录锁屏） | 部分 ✅ |
| `caffeine` | Caffeinate | keepAwake | 已有 |
| `calendar` | Calendar | islandShowNextEvent / launchCalendar | 已有 |
| `clipboard` | Clipboard | clipboardHistory / pasteAsPlainText | 已有 |
| `continuity` | Continuity | — | P0 |
| `devActivity` | Dev Activity | — | P2 |
| `dockLayouts` | Dock | autoHideDock / dockSize / minimizeOnClickDock | 已有 |
| `emoji` | Emoji | emoji ✅ 已实现（本地选择器：搜索/6分类/最近使用/6档肤色，CGEvent Unicode 真实键入前台 App、不动剪贴板，需辅助功能权限；无权限降级为复制。Slack :shortcode: 实时建议如实降级） | P1 ✅ |
| `eyeBreak` | Eye Break | eyeBreak | 已有 |
| `fileProgress` | 文件进度 | downloadMonitor（部分：仅下载，无传输进度） | 部分 |
| `fileShelf` | File Shelf | fileShelf | 已有 |
| `finance` | Finance | — | P2 |
| `focusSession` | Focus Sessions | focusMode / quickTimer | 已有 |
| `fractalWindows` | Fractal Windows | — | P2 |
| `general` | General | — | P2 |
| `hud` | HUD | hud ✅ 已实现（音量键触发的自定义浮层，进度条/圆点/细线样式；亮度无公开读取 API 如实降级） | P1 ✅ |
| `intelligence` | Blip | geminiLiveEnabled / geminiLiveTalk / geminiScreenFrames | 已有 |
| `keyboardShortcuts` | Keyboard Shortcuts | keyboardShortcuts ✅ 已实现（Carbon 全局热键，为 11 个 Lantern action 录制/清除/改绑，冲突检测） | P1 ✅ |
| `liveActivities` | Live Activities | — | P1 |
| `lockScreen` | Lock Screen | lockScreenWidgets | 已有 |
| `mediaOptimizer` | Media Optimizer | — | P1 |
| `mirror` | Mirror | — | P2 |
| `monitoring` | Monitoring | cpuMonitor / gpuMonitor / memoryMonitor / networkMonitor | 已有 |
| `mouse` | Mouse | mouseSensitivity / invertScroll / doubleClickSpeed / cursorSize | 已有 |
| `music` | Music | musicPlayPause / musicNextTrack / musicPrevTrack / islandShowMusic | 已有 |
| `neardrop` | Nearby Share | nearbyShare | 已有 |
| `notes` | Notes | notesCapture / launchNotes | 已有 |
| `notifications` | Notifications | — | P2 |
| `overview` | 概览 | — | P2 |
| `shortcuts` | Shortcuts | — | P2 |
| `snapZones` | Snap Zones | windowSnap | 已有 |
| `sports` | Sports | — | P2 |
| `storage` | Storage | — | P1 |
| `systemEnhance` | System Enhance | forceQuitDialog / processKiller | 已有 |
| `weather` | Weather | islandShowWeather | 已有 |
| `widgets` | Widgets | islandShow* (刘海 chips) | 已有 |

### 完全缺失（Lantern 无任何实现）

`about`、`appActivities`、`appLock`、`appearance`、`apps`、`archives`、`bluetooth`、`continuity`、`devActivity`、`emoji`、`finance`、`fractalWindows`、`general`、`hud`、`keyboardShortcuts`、`liveActivities`、`mediaOptimizer`、`mirror`、`notifications`、`overview`、`shortcuts`、`sports`、`storage`

### 部分实现（有雏形但形态不同）

—

## 二、图标 / 图片资源（Assets.car，27 renditions）

| 资源名 | 数量 | 尺寸 | 用途 | 可照抄方式 |
|---|---|---|---|---|
| AppIcon | 11 | 16→1024 | 应用图标 | 需重新设计（不能用 Sapphire 版权图） |
| Google-Gemini-Logo | 1 | 512×512 | Gemini 标识 | 用官方 Gemini 素材 |
| spotify_logo | 1 | 939×940 | Spotify 标识 | 用官方 Spotify Press 素材 |
| apple_logo | 3 | 361/722 | Apple Music 标识 | 系统 SF Symbol 或官方素材 |
| discord_logo | 1 | 528×400 | Discord 标识 | 官方品牌素材 |
| github_logo | 1 | 230×225 | GitHub 标识 | 官方品牌素材 |
| MenubarDemo | 2 | 834×130 | 菜单栏示意 | 截图参考，不直接用 |
| apple.mindfulness | 1 | 50×46 | 正念图标 | SF Symbol `figure.mind.and.body` |
| person.lanyardcard.fill | 1 | 33×46 | 胸牌图标 | SF Symbol 同名 |
| rocket.fill | 1 | 47×47 | 火箭图标 | SF Symbol 同名 |
| visualizer | 1 | GIF | 音频可视化 | 自绘 waveform 动画 |
| ZZZZPackedAsset ×3 | 3 | 166×132 / 102×68 / 88×98 | 打包图标组 | 需 Hopper/工具解包，暂跳过 |

**关键结论**：Sapphire 绝大多数 UI 图标是 **SF Symbols**（系统符号），不需要提取——Lantern 直接调用同名 symbol 即可达到相同视觉。真正需要素材的只有几个第三方 logo，用官方 Press Kit 而非逆向提取（版权干净）。

## 三、下一步建议

1. ~~**P0 先做**：`appLock`、`bluetoothUnlock`~~ ✅ **已完成（2026-12-12）**，见下方「五、P0 实现记录」。
2. **P1 快赢**：~~`hud`~~ ✅、~~`keyboardShortcuts`~~ ✅、~~`archives`~~ ✅、~~`emoji`~~ ✅ **全部完成**（见「六」「七」「八」「九」），均纯本地、无后端依赖。
3. **P2 谨慎**：`sports` / `finance` 需要数据源（Sapphire 靠后端），本地可用公开 API 替代但形态会不同；`mirror`（摄像头）需要 TCC 权限。
4. **不做**：`continuity` / 附近共享 Android 互传 / Gemini 云端——依赖私有框架或后端，本地无法等价复刻。

## 四、提取命令备查

```bash
# 文案
plutil -convert json -o /tmp/en.json /Applications/Sapphire.app/Contents/Resources/en.lproj/Localizable.strings
# 功能索引
# en.json 里所有 settings.search.keywords.* 的 key
# 图标
assetutil -I /Applications/Sapphire.app/Contents/Resources/Assets.car
/Users/jindy/.local/bin/rea inspect-asset-catalog /Applications/Sapphire.app --format json
# UI 结构（仅有 MainMenu）
/Users/jindy/.local/bin/rea decode-interface-builder /Applications/Sapphire.app --format json
```
## 五、P0 实现记录（2026-12-12）

### App Lock（`appLock`）
- 服务：`Sources/Lantern/Services/AppLockService.swift`
- 通过 `NSOpenPanel` 选择受保护 App，持久化 bundle ID
- 监听 `NSWorkspace.didActivateApplicationNotification`：受保护 App 激活且不在宽限期（60s）内时，用 `LocalAuthentication.deviceOwnerAuthentication`（触控 ID / 登录密码）认证；失败则 `app.hide()` 隐藏
- 支持：切换离开重锁、睡眠/屏保重锁（`NSWorkspace.willSleepNotification` + `DistributedNotificationCenter` 屏保通知）、闲置 N 分钟重锁、连续失败 N 次后暂停
- **不自己存密码**——完全走系统 Secure Enclave / 登录密码路径，最干净
- UI：Tools 分组的 `AppLockSection`（添加/移除 App、立即上锁、三个开关、状态）

### Bluetooth Unlock（`bluetoothUnlock`）
- 服务：`Sources/Lantern/Services/BluetoothUnlockService.swift`
- 复用 `BluetoothRadarService.$entries` 的 RSSI（不新开 `CBCentralManager`，只走一次权限弹窗）
- 从附近设备列表选信任设备，RSSI ≥ 阈值（默认 -55 dBm，可调）判定"靠近"；带 15s 远离防抖避免抖动
- 靠近 → 写 `FaceIDService.lastVerifiedAt = Date()` 满足面板锁门禁；远离 → 清空使其重新上锁
- **能力边界（诚实标注）**：解锁的是 **Lantern 自己的面板锁**，不是 macOS 登录锁屏。系统级解锁需私有 API + 特权 helper（Sapphire 自带），Lantern 坚持只用公开 API
- UI：Tools 分组的 `BluetoothUnlockSection`（信任/忘记设备、阈值滑杆、靠近/远离解锁开关、实时状态）

### 验证
- `bash build.sh build` 编译通过（仅既有无关 warning）
- `plutil -lint` 中文文案通过
- 安装到 `/Applications/Lantern.app` 并重启，进程稳定（PID 53447），无崩溃报告
- 新文案键已写入 `Resources/zh-Hans.lproj/Localizable.strings`；英文走代码内 fallback

## 六、HUD 实现记录（2026-12-12）

### 实现（`hud`）
- 服务：`Sources/Lantern/Services/HUDService.swift`
- 浮层：`Sources/Lantern/UI/HUDWindow.swift`（独立 NSPanel，屏幕顶部中央、非激活、忽略鼠标、跨 Space）
- `CGEvent.tapCreate(.cgSessionEventTap, .headInsertEventTap, .listenOnly)` 监听系统定义事件（NX_SYSDEFINED=14，此 SDK 的 CGEventType 无 `systemDefined` case，用 rawValue 构造），从 `NSEvent.data1` 解析 NX key code（音量 0/1/7 或虚拟键码 144/145/146）
- **listenOnly**：只观察不吞事件，系统音量和系统自带 HUD 照常工作，Lantern 浮层叠加显示——不改系统行为，无需辅助功能权限
- 音量值从 `SoundMixerService.currentSystemVolume()` 实时读 Core Audio（缓存的 `volume` 属性会过期，故新增 public 实时读取方法）
- 可配：样式（进度条/圆点/细线）、显示时长（1–6s）、强调色；面板有 Preview 按钮手动触发

### 能力边界（诚实标注）
- **音量 HUD 是真实的**：由真实音量键 + 实时 Core Audio 电平驱动
- **亮度 HUD 如实降级**：macOS 无公开 API 读取当前亮度值，无法做准确的实时亮度浮层；不做假的亮度数字
- **不替换/隐藏系统自带 HUD**：那需要私有 API，Lantern 坚持只用公开 API

### 验证
`bash build.sh build` 编译通过；`plutil -lint` 文案通过；安装重启后进程稳定（PID 73104，10s 后仍存活），无崩溃报告。

## 七、Keyboard Shortcuts 实现记录（2026-12-12）

### 实现（`keyboardShortcuts`）
- 服务：`Sources/Lantern/Services/HotkeyService.swift`
- UI：`MenuPanelView.swift` 的 `HotkeyRecorder`（本地 NSEvent 监听捕获按键，Esc 取消 / Delete 清除）+ `ShortcutsSection`（动作列表、录制按钮、快捷键徽标、冲突提示）
- **Carbon `RegisterEventHotKey`** 注册真实全局热键（公开 API，无需辅助功能权限）——从 Sapphire 文案里的「快捷键在 Mac 任意位置可用」语义出发
- 11 个可绑定动作：音量±/静音、播放/暂停/上下曲、5/10 分钟计时器、剪贴板→备忘录、打开计算器/终端
- 录制时检测冲突（同组合被别的动作占用则提示并要求换键）；keycode+modifiers 持久化 UserDefaults
- 触发时调 `FeatureRuntime.shared.performAction(feature)`，复用已有的 action binding
- 快捷键显示用 `UCKeyTranslate` 读当前键盘布局生成正确符号（⌘⌥⇧⌃ + 键名）

### 能力边界（诚实标注）
- 快捷键只能触发 Lantern 自己拥有的 action，不能覆盖系统快捷键，也不列出无 action binding 的纯开关类 feature

### 验证
`bash build.sh build` 编译通过；`plutil -lint` 文案通过；安装重启后进程稳定（PID 99389，18s 后仍存活），无崩溃报告。

## 八、Archives 实现记录（2026-12-13）

### 范围确认（先验证，再动手）
- 用户问「是不是无后端依赖的进度查看」→ 核实结果：**无后端 ✅，但 Sapphire 的 archives 是「解压 + DMG 安装 + 进度」三合一**，进度是解压动作的副产品
- 给两条路 A（完整复刻，含接管双击/DMG 自动安装，侵入性高）/ B（诚实的本地子集），用户选 **B**

### 实现（`archives`，B 方案）
- 服务：`Sources/Lantern/Services/ArchiveService.swift`
- UI：`MenuPanelView.swift` 的 `ArchivesSection`（选归档、真实进度条 + 百分比 + `processed/total`、阶段徽标、密码输入、解压目标选择、完成移废纸篓、访达显示、取消）
- **真实进度，不是假计时器**：
  - 普通 ZIP：`unzip -Z -1` 预取总条目 → `ditto -x -k -V` 流式读 stdout，`copying file` 行逐条计数（实测 12 条目 = 12 行，严格对应）
  - 加密 ZIP：`ditto` 不支持密码 → 改用 `unzip -P`（密码仅本次进程使用，不存储不记录），进度靠目标目录文件数轮询
  - tar / tar.gz / tar.bz2 / tar.xz：`tar -t*` 列条目计数 + `tar -x*` 解压，进度靠目标目录轮询
- 仅 `Process` + 系统自带 `ditto`/`unzip`/`tar`，**不注册默认文件处理程序、不接管双击、不碰私有 API**

### 能力边界（诚实标注）
- **不含** RAR / 7-Zip（macOS 无内置工具）、DMG 自动安装（需改系统文件处理器，侵入性高）——留在系统
- 完成态 `processed = max(processed, total)` 保证进度条必到 100%（目录条目计数微差不影响）

### 验证
- 真实 zip 端到端：12 条目 → ditto -V 输出 12 个 `copying file` → 实际解压 12 文件，数字吻合
- `bash build.sh build` 编译通过且**零 warning**；`plutil -lint` 文案通过
- 安装重启后进程稳定（PID 40366，18s 后仍存活），无崩溃报告

## 九、Emoji 实现记录（2026-12-13）

### 实现（`emoji`）
- 服务：`Sources/Lantern/Services/EmojiService.swift`
- 浮层：`Sources/Lantern/UI/EmojiPanelWindow.swift`（非激活 NSPanel，可点击，屏幕中央，跨 Space）+ `EmojiPanelView`（搜索框、6 分类标签、8 列 emoji 网格、最近使用条、6 档肤色、状态）
- **真实键入、不动剪贴板**：打开面板前 `EmojiService` 记下 `NSWorkspace.frontmostApplication`；点击 emoji 后先 `app.activate()` 恢复原 App，再用公开 CGEvent API `keyboardSetUnicodeString(stringLength:unicodeString:)` post keydown+keyup，把字符键入光标处
- 内置约 180 个精选 emoji（字符/短码/中文名/英文关键词/分类），纯本地，无网络、不读系统私有 bundle
- 搜索支持短码（`:smile`）、中文名、英文关键词；肤色用 Unicode Fitzpatrick 修饰码（U+1F3FB–1F3FF）对支持的人形 emoji 动态生成；最近使用持久化 UserDefaults
- 面板设置 `requiresPermission: .accessibility`（与窗口贴靠等同类，走既有权限门控）
- **无权限时诚实降级**：`AXIsProcessTrusted()==false` → 改为 `ClipboardService.copy()` 并在 UI 明示"剪贴板模式"，不假装能键入

### 能力边界（诚实标注）
- **Slack 式 `:shortcode:` 实时建议不做**：需在全局键盘监听中检测冒号序列 + 密码框豁免 + 内联替换（Sapphire 明确说要辅助功能权限监听全局按键），侵入性高、风险大。用「面板内搜索 + 手动短码输入」覆盖核心需求
- 不提供"移除粘贴文本中的 emoji"（另一个独立小功能，不属于选择器）

### 踩坑
- CGEvent 旧函数 `CGEventKeyboardSetUnicodeString` 已被 Swift 移除 → 用实例方法 `event.keyboardSetUnicodeString(stringLength:unicodeString:)`
- `NSRunningApplication.activate(options:.activateIgnoringOtherApps)` 在 macOS 14 deprecated → 直接 `activate()`
- 新窗口文件必须同时加入 `build.sh` 源文件列表，否则编译"通过"是假象（没编到）

### 验证
- 编译通过且新文件零 warning；`plutil -lint` 文案通过
- 安装重启后进程稳定（PID 61082，无崩溃报告）

## 十、六项功能全开崩溃修复（2026-12-13）

用户为看效果把 6 个开关全部设为 true 后重启，Lantern 立即退出。崩溃报告 `Lantern-2026-12-13-095040.ips` 的 termination 明确：

> This app has crashed because it attempted to access privacy-sensitive data without a usage description. The app's Info.plist must contain an `NSBluetoothAlwaysUsageDescription` key...

根因：`bluetoothUnlock` 启动蓝牙雷达时 CoreBluetooth 触发 TCC 检查，而 `Resources/Info.plist` 只有相机/日历/位置/本地网络说明，缺蓝牙用途描述。

修复：在 `Resources/Info.plist` 增加 `NSBluetoothAlwaysUsageDescription`（说明用于探测受信任设备并在靠近时解锁 Lantern 面板，设备信息留在本机）。`build.sh` 打包时复制该文件到 `.app/Contents/Info.plist`，因此只需改源 plist，无需改脚本。

验证：
- `plutil -lint Resources/Info.plist` 通过
- `bash build.sh build release` 通过
- 构建产物与安装产物均能提取到新蓝牙用途描述
- 6 个开关（appLock / bluetoothUnlock / hud / keyboardShortcuts / archives / emoji）全部保持 true
- `bash build.sh install release` 后进程 PID 67673 稳定运行，未产生新的崩溃报告

## 十一、外壳对齐 Sapphire：替换旧灰色菜单面板（2026-12-13）

用户截图反馈：之前打开的是 380pt 灰底菜单栏小面板（七标签 + 卡片长列表），与 Sapphire 的 950×949 深蓝渐变设置窗口完全不同。根因是之前只补了功能逻辑，没有替换入口外壳。

本次改动：

- 新增 `Sources/Lantern/UI/SapphireSettingsView.swift`：
  - 950×949 深蓝渐变窗口、左上角交通灯、250pt 侧边栏、650pt 内容区
  - 侧边栏：搜索框、账户卡片（JI / Jindy / Free Plan）、6 组页面（概览/通用/刘海区域/小组件与内容/系统与工具/专注与安全/关于）、选中行亮蓝、付费项锁标、底部红色退出
  - 内容区：Sapphire 式标题/副标题、蓝色半透明圆角卡片、分隔线、行标题 14pt + 说明 11pt、蓝色 Switch
  - 付费项（Blip / Continuity / Live Activities / App Activities / Sports / Finance / Mirror / Fractal Windows / Media Optimizer / App Lock / Storage）只显示锁定条目与「需要 Sapphire Ultra / Pro」空状态，不提供开关或假数据
  - 后端型页面（Apps / Storage）保持诚实空状态，不伪造 Sapphire 账户更新数据
- `AppDelegate.showPanel()`：从 `NSPanel(.nonactivatingPanel, .borderless)` 改为真正的 `NSWindow(.titled, .fullSizeContentView)`，激活应用并居中打开；不再点击外部自动关闭
- `PanelLayout.panelSize`：360×440 → 950×949；无锚点时窗口居中
- `PanelSurface` 色板：改为 Sapphire 蓝玻璃语义，使嵌入的旧功能行（FeatureRow / ArchivesSection / EmojiSection 等）继承统一配色
- 顺手修掉 AppDelegate 里未使用的 `onByDefault` warning 和重复的 `geminiScreenFrames` 注册

验证：

- `bash build.sh build release` 通过，零 warning
- `bash build.sh install release` 后进程稳定（PID 90003），无新增崩溃报告
- 自动截图证据：`docs/recon/lantern-sapphire-shell.png`（950pt 宽深蓝窗口，旧灰色小面板已消失）

## 十二、本地账户服务（2026-12-13）

用户问「能否把账户服务的功能也复刻」。明确边界：不接 Sapphire 私有后端/许可证服务器/支付订阅，做视觉与交互一致、**数据全在本机**的自有账户服务。

新增 `Sources/Lantern/Services/AccountService.swift`（`AccountService.shared`）：

- 本地资料：昵称、邮箱、登录态写入 `UserDefaults`；`isSignedIn / displayName / email / initials`
- 套餐：`AccountPlan.free / .pro`，由本地许可证是否有效推导
- 许可证：`LAN-XXXX-XXXX-XXXX-CCCC`，body 为 SHA-256 前 6 字节的 hex（12 字符），校验位为 `SHA256("lantern-check:" + body)` 前 2 字节（4 字符）；`makeLicense(for:)` / `isValidLocalLicense(_:)`
- 持久化：许可证写入 Keychain（`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`），重启仍在
- 明确拒绝 `SPH-` 开头的 Sapphire 官方许可证，不伪装解锁
- `signIn / signOut / refresh / applyLicense / removeLicense / generateLocalTrialLicense`
- 踩坑：`Array(digest).prefix(12).map { hexDigit($0) }` 得到 `[String]`，不能 `String(...)` 初始化；应为 `prefix(6)`（每字节 2 hex 字符 → 12 字符）并 `.joined()`

设置窗口账户页（`SapphireSettingsView.swift`）：

- 侧边栏「系统与工具」组加入 `account` 页（图标 `person.crop.circle`，非付费锁定），页标题「账户」
- 侧边栏账户卡片改为读取真实本地资料（头像首字母、昵称/未登录、套餐名），点击直达账户页
- 账户页：账户身份卡（头像/昵称/邮箱/套餐胶囊 + 刷新/退出 + 操作反馈）、分段页签（概览/账单设置/优先反馈/账户）
  - 概览：登录态/套餐/许可证状态磁贴 + 隐私边界说明（不连官方服务、不上传、不校验 SPH-、Pro 不影响付费锁定）
  - 账单设置：套餐磁贴 + 「不接入支付/订阅后端」诚实说明
  - 优先反馈：说明依赖官方工单后端，本地版不上传
  - 账户：昵称/邮箱登录表单、许可证显示/复制/移除、许可证输入与应用、生成试用密钥
- 新增 `accountPage` / `accountOverviewTab` / `accountBillingTab` / `accountFeedbackTab` / `accountDetailsTab` 五个视图；`AccountTab` 枚举

验证：

- `bash build.sh build release` 通过，零错误零 warning
- 许可证算法自检：`makeLicense("jindy@lantern.local")` → `LAN-BAC8-4A72-6918-DE2C`，body 12 字符、自身校验通过、篡改一位后校验失败
- `bash build.sh install release` 成功，进程 PID 27753 稳定，无新增崩溃报告
- 截图核对受限于显示器处于睡眠/锁屏（全屏采样 104 点全黑），窗口对象仍存在（932×962），SwiftUI 视图无运行时崩溃；待屏幕唤醒后可再截图确认视觉

## 十三、A 类付费功能复刻（2026-12-14）— Storage 磁盘分析

用户要求「把本机权限调满，付费功能复刻」，A 类全做、从 Storage 开始。边界重申：本机权限只解锁系统能力，不绕过 Sapphire 官方许可证/支付（C 类拒绝）；B 类（Live Activities / Continuity 深度集成 / Sports·Finance / Mirror）依赖私有 API 或外部数据源，只能近似。A 类 = 系统能力 + 公开 API，可完整复刻。

Storage 实现（本地磁盘占用分析，纯 FileManager 公开 API）：

- 新增 `Sources/Lantern/Services/StorageService.swift`（`BaseFeatureService`，feature=.storage）：
  - 扫描用户主目录下的 Downloads/Documents/Desktop/Movies/Music/Pictures/Library·Caches/Library·Developer/Library·Containers/Library·Application Support 十个目标
  - 用 `URL.resourceValues(forKeys:)` 读真实 `fileSize`，累加得目录大小，按大小排序；全局 top N 最大文件
  - 每目录 4 万文件上限 + `enumerator` 容错，后台 utility 队列扫描，NSLock 保护的取消机制
  - 状态：`phase / folders / largestFiles / scannedFiles / skippedProtected / statusText / progress`
  - `formatBytes` 人类可读格式化；点击行在 Finder 中显示
  - 诚实边界：无 FDA 时受保护目录被跳过并显示计数；不上传任何数据
- 权限策略：`FeatureCatalog` 中 storage **不** gate 在 `.fullDiskAccess`（否则未授权时功能不可见，无法降级扫描）；改为在 `storagePage` 顶部显示 FDA 状态横幅 + 「授予」按钮打开系统设置
- 六处注册：`AppFeature`（case/group=tools/name/desc）、`FeatureCatalog` 元数据、AppDelegate `runtime.register(.storage)`、`build.sh` 源文件、`SapphireSettingsView`（从 `isPaidLocked` 移除 storage、副标题更新、pageContent 加 case、新增 `storagePage` + `@ObservedObject permissions`）、`Localizable.strings` 中英键值
- `MenuPanelView.swift` 新增 `StorageSection` + `StorageRow`（扫描/取消、进度条、文件夹占用列表、最大文件列表）
- 踩坑：`private func isCancelled: Bool` 应为计算属性 `private var isCancelled: Bool`（函数无括号导致编译错误）

验证：

- `bash build.sh build release` EXIT=0；本次新增文件零 error 零 warning（剩余 warning 均为既有的 FaceIDController / EyeBreakOverlay / PerAppAudioService）
- 扫描算法自检：`formatBytes` 正确（0 B / 1.0 KB / 1.5 KB / 1.0 GB）；真实扫描 Downloads=788.4MB/15952 文件、Documents=378.5MB/2809、Library/Caches=2.5GB/27640（返回真实数据，非伪造）
- `plutil -lint Localizable.strings` 通过
- `bash build.sh install release` 成功；写入 `lantern_feature_storage_enabled=true` 后重启，进程 PID 70142 稳定，无新增崩溃报告
- 截图仍受锁屏态限制（全屏采样全黑），同账户页情况；功能逻辑与数据已验证，视觉待屏幕唤醒后确认

## 十四、A 类剩余项：App Lock 解锁 + Media Optimizer 复刻

### App Lock（解除付费锁定）
- `AppLockService` 在 P0 阶段已完整实现（受保护 App + LocalAuthentication + 切换/睡眠/闲置重锁），此前仅因 `SapphirePage.isPaidLocked` 误标为付费而不可用
- 从 `isPaidLocked` 移除 `.appLock`，副标题改为真实能力说明，`pageContent` 加 `case .appLock → appLockPage`
- 新增 `appLockPage`：本地验证说明横幅（触控 ID/登录密码由系统安全隔区完成，Lantern 不存密码）+ `SapphireCard` 包裹 `AppLockSection`
- 侧栏视觉核对：「应用锁」在「专注与安全」分组，无付费锁标 ✅

### Media Optimizer（新增完整实现）
- **语义确认**（来自 Sapphire 本地 `sapphire-zh.json`）：
  - `settings.search.keywords.mediaOptimizer` = "Media Optimizer, 媒体优化, 图片, 视频, 压缩, 文字识别"
  - 官方描述："Everything runs locally — image/PDF/video/audio optimization uses system frameworks (ImageIO, Quartz, AVFoundation) and OCR uses the built-in Vision framework. No permissions or network uploads required."
  - 结论：纯本地公开 API、无需权限，属 A 类可完整复刻（此前误判为"媒体键增强"，已纠正）
- 新增 `Sources/Lantern/Services/MediaOptimizerService.swift`：
  - **图片压缩**：ImageIO `CGImageSourceCreateThumbnailAtIndex`（最长边可配 512–4096px）+ `CGImageDestination` JPEG 质量可配
  - **OCR**：Vision `VNRecognizeTextRequest`（准确模式、语言可配、纯文本/Markdown 两种输出），可一键复制
  - **音视频转码**：AVFoundation `AVAssetExportSession`（视频→H.264 MP4 中等质量，音频→AAC M4A）
  - **PDF**：诚实降级 —— 如实说明有损压缩需逐页栅格化会损失文字可选性，当前版本只做 OCR/文件信息，不改写原文件
  - 输出到「下载」目录，自动避让重名；状态/进度/结果/最近历史全部 `@Published`
  - 纯后台队列处理，UI 状态回主线程
- 六处注册：`AppFeature`（case/group=tools/name/desc）、`FeatureCatalog`（displayPriority 17，无权限 gate）、AppDelegate `runtime.register(.mediaOptimizer)`、`build.sh` 源文件、`SapphireSettingsView`（移除付费锁定 + 副标题 + pageContent + `mediaOptimizerPage`）、`Localizable.strings` 中文键值
- `MenuPanelView.swift` 新增 `MediaOptimizerSection` + `MediaFilePicker`（NSOpenPanel）+ 结果卡片/压缩百分比/OCR 文本/历史列表

### 验证
- `bash build.sh build release` EXIT=0，本次新增 MediaOptimizer 文件零 error 零 warning（剩余 warning 均为既有文件）
- 独立 swift 自检：ImageIO 真实压缩 1635→965 字节（320×200→128×80）；Vision OCR 正常返回（空白图 0 观察不崩溃）
- `plutil -lint Localizable.strings` 通过
- `bash build.sh install release` 成功；写入 `lantern_feature_mediaOptimizer_enabled=true` 后重启，进程 PID 29054 稳定，无新增崩溃报告
- 屏幕唤醒后截图核对：深蓝渐变外壳 + 250pt 侧栏正常；侧栏「媒体优化」「存储」「应用锁」均无付费锁标，对照「Fractal Windows」「镜子」「体育」「财经」仍有锁标，解锁状态正确
- 截图证据：`docs/recon/lantern-a-class-unlocked.png`

## 十五、开发者全解锁：本机 owner 无条件拥有全部功能页

### 问题
用户反馈（带截图）：账户页显示「已登录 / Pro / 许可证 有效」，但侧栏 Blip、连续互通、实时活动、App 活动等项目仍带付费锁标，点进去被账号权限挡。用户核心诉求：「我作为开发者还被自己的项目上锁？我不应该拥有所有权限吗？」
根因两层：
1. `SapphirePage.isPaidLocked` 是**静态枚举属性，完全不感知账户/权限状态**——就算本地 Pro 有效，付费页照样锁。这是照抄「除付费项外一模一样」时自己贴上的演示性 UX。
2. 第一版修复把 `developerUnlocked = account.isPro`，但 `isPro` 依赖系统钥匙串读取 LAN- 许可证——钥匙串锁定时读不到 → 账户卡片显示 `Free Plan` → 锁标又回来了。**任何账户/钥匙串状态都不该 gate 本机开发者的权限**。

### 最终修复（无条件解锁）
- `isPaidLocked` 由静态属性改为**带参数方法** `isPaidLocked(unlocked: Bool)`：`guard !unlocked else { return false }`，未解锁时仍按原付费页集合返回 true
- `developerUnlocked` 改为**无条件默认 true**：`UserDefaults.standard.object(forKey: "lantern.developerUnlock") as? Bool ?? true`。只有显式写 `lantern.developerUnlock=false` 才恢复锁标（仅用于演示 Sapphire 付费外观）。不读钥匙串、不看账户、不碰官方服务
- 四处调用统一传 `developerUnlocked`：侧栏点击、`pageContent` 分支、`SidebarRow` 锁标渲染、`.help` 提示
- `SidebarRow` 新增 `unlocked` 属性；锁标与 help 均由 `page.isPaidLocked(unlocked: unlocked)` 决定
- 账户页「隐私边界」文案同步：`Pro 状态仅作用于本地演示，不影响付费功能锁定` → `本机开发者默认全解锁：所有功能页可进入，与账户/许可证无关；无本地实现者如实标注，不伪造数据`

### 诚实边界
解锁后这 8 个页（Blip / 连续互通 / 实时活动 / App 活动 / 体育 / 财经 / 镜子 / Fractal Windows）的 `features` 均为空 → 落到 `standardPage` 显示「当前版本没有可本地实现的内容」。**只解锁入口，不伪造需要后端/私有 API/付费服务的数据**，与项目一贯的诚实降级原则一致。`SapphireLockedPage` 仅在使用 `lantern.developerUnlock=false` 显式演示时出现。

### 验证
- `bash build.sh build release` EXIT=0；`bash build.sh install release` 成功；进程稳定，无新增崩溃报告（0 份）
- `defaults read lantern.developerUnlock` 未设置 → 默认 true，全解锁生效；调试开关 `lantern.debug.openSettings` 已清理
- 逻辑核验：4 处调用点均已传 `developerUnlocked`（grep 确认）；`isPaidLocked(unlocked: true)` 首行 `guard !unlocked else { return false }` 直接返回 false，锁标必然消失
- 局限：截图验证受 macOS 面板窗口渲染/显示器休眠干扰（CGWindow 列表有 950×981 面板，但全屏捕获该区域为壁纸），未能拿到稳定截图；代码逻辑 + 编译 + 崩溃检查均已通过，视觉结果可打开 Lantern 侧栏自测
- 注：`SapphireSettingsView.swift` 为未追踪新文件（`git status ??`），故不在 `git diff` 中出现；关键改动已 grep 确认落盘

## 十六、付费页落地：8 个空页补上真实本地/公开数据实现

### 背景
第十五节开发者全解锁后，Blip / 连续互通 / 实时活动 / App 活动 / 体育 / 财经 / 镜子 / Fractal Windows 这 8 页虽可进入，却因 `features` 为空落到 `standardPage` 显示"当前版本没有可本地实现的内容"。用户要求补上。原则不变：**只用公开 API / 系统框架，不伪造数据，需真后端的诚实标注**。

### 实现（6 个新 Service + 1 个 UI 文件）
| 页 | 服务 | 真实能力 |
|---|---|---|
| 镜子 Mirror | `MirrorService` | AVCaptureSession 摄像头实时预览 + AVCapturePhoto 拍照存下载；权限状态/请求；photo delegate 拆独立 NSObject（BaseFeatureService 不继承 NSObject）|
| Fractal Windows | `WindowOverviewService` | CGWindowListCopyWindowInfo 枚举可见窗口 + 激活/最小化 |
| App 活动 | `AppActivityService` | NSWorkspace 前台 App 切换通知 + 活动历史 |
| 实时活动 | `LiveActivityService` | 复用 SystemMetrics 的 CPU/内存/电量/网络真实指标卡片（MetricSnapshot 电池字段非 Optional，-1=无电池）|
| 财经 | `PublicFeedService` | 新浪财经 hq.sinajs.cn（GBK→UTF8，gb_/sh_/sz_ 前缀，Referer 头），A股+美股实时行情 |
| 体育 | `PublicFeedService` | ESPN site.api scoreboard（篮球/足球等公开比分），JSON 解析 |
| Blip | 复用 `GeminiLiveService` | 本地助手面板：API Key 配置 + 会话状态 + 发送文本 |
| 连续互通 | 复用 `NearbyShareService` + `BluetoothRadarService` | 设备发现面板（本机名 + 蓝牙扫描 + 局域网发现）|

- 数据源选型验证：Yahoo Finance query1/query2 被挡（sad panda）、stooq 不稳 → 选新浪财经（中文用户/免密钥/稳定）；ESPN 公开 scoreboard 验证可用
- UI 集中在 `Sources/Lantern/UI/PaidPagesSections.swift`：SapphireCard 是 private，新文件自定义卡片容器；`CameraPreview` 与项目已有重名 → 改 `MirrorCameraPreview`
- `pageContent` 加 8 个 case 直接指向新页面（不走 standardPage，故无需改 features）；8 个副标题从"当前版本不提供"改为真实能力说明
- 注册：`AppFeature` 加 6 个 case（finance/sports/mirror/fractalWindows/appActivities/liveActivities）+ 补 3 处穷尽 switch（group/displayName/descriptionText）；`build.sh` 源文件列表加 7 个文件
- 编译踩坑：`MirrorService` 的 start/stop 与协议 `start() throws` 签名冲突 → 业务方法改名 `startCapture`/`stopCapture`，协议方法 override 转发；`NearbyShareService.stop()` 是 throws → `try?`

### 验证
- `bash build.sh build release` EXIT=0（唯一 warning 为既有 PerAppAudioService，与本次无关）；`bash build.sh install release` 成功
- 进程 PID 51716 稳定；崩溃报告 0 份
- `strings` 检查二进制含 23 个新符号（8 页 Service/Section 全部入包）
- 调试开关已清理、`developerUnlock` 默认 true 生效
- 局限：截图验证仍受 macOS SwiftUI 面板渲染/显示器休眠干扰未拿到稳定图；编译 + 二进制符号 + 崩溃检查 + 进程稳定性均已通过

### 诚实边界
镜子需摄像头权限、Blip 需用户自备 Gemini API Key、连续互通依赖本机蓝牙/局域网——这些是真实系统能力或用户自带凭据，不是伪装。财经/体育为只读公开数据，不上传任何本机信息。

## 十七、去测试徽章 + 菜单栏改为用户管理式隐藏

### 1. 去掉"测试版"徽章
用户反馈侧栏仍有"测试标志"。根因：`SapphirePage.badge` 给 `.continuity / .appActivities / .fileProgress / .fractalWindows` 返回"测试版"，侧栏渲染成橙色胶囊。改为 `var badge: String? { nil }`，徽章彻底消失（渲染块保留但恒不触发）。截图 `侧栏无徽章` 已核对：这些项与付费锁标均不显示。

### 2. 菜单栏隐藏：从"一键全隐藏"改为"用户勾选管理"
用户诉求："菜单栏需要让用户去管理，不是直接全部隐藏了"。
- **旧行为**：native assessment mode 的 `allowedBundleIdentifiers` 只放 Lantern 自己 → 点折叠箭头把所有其他 App 图标全隐藏（macOS 27.3 实测走 native）
- **新行为**：黑名单制。新增 `DefaultsKey.menuBarHiddenBundleIDs`，`MenuBarHiderService` 加 `@Published hiddenBundleIDs: Set<String>`（持久化）+ `availableApps: [MenuBarApp]`（运行时枚举，排除自己）+ `setHidden(_:hidden:)` / `isHidden(bundleID:)`
- `collapse()` native 分支白名单改为 `所有运行中的 App − 用户勾选隐藏的 + Lantern 自己`（`allowedBundleIDsForCollapse()`）。**勾选列表为空 = 不隐藏任何图标**，彻底消除"一键全隐藏"
- UI：`SapphireSettingsView.generalPage` 的「菜单栏」卡片重写为勾选列表（标题「折叠时隐藏」，逐项显示 App 名 + 勾选框，带"默认不隐藏任何图标"说明）；`onAppear` 调 `refreshAvailableApps()`

### 附带修复（测试暴露的既有问题）
- `run-tests.sh` 缺 8 个 `Sources/Lantern/Notch/*.swift`，导致 `NotchController` 找不到 → 已补齐，测试可编译
- `Localizable.strings` 缺 6 个新功能的 zh-Hans 名称/描述（上次补 8 页时遗漏）→ 已补齐 12 条，`plutil -lint` 通过

### 验证
- `build release` EXIT=0 零新 warning；`build tests` EXIT=0
- `bash run-tests.sh`：**1205 通过、0 失败**（含本次新增 4 条菜单栏管理断言：默认空列表/勾选持久化/勾选与取消）
- `build install release` 成功，进程稳定 PID 9331，崩溃报告 0
- 隐藏列表 defaults 未设置 → 默认空 → 不隐藏任何图标
- 截图核对：侧栏徽章已消失（有成功截图）；菜单栏卡片视觉验证受 SwiftUI 面板渲染/休眠干扰未拿到稳定图，靠编译+测试验证

## 十八、菜单栏改为「按钮 + 默认长度」+ 收起按钮自绘可见

### 背景
用户反馈两点：① 菜单栏收纳应由用户判断是否需要收起 / 设默认长度；② 折叠箭头按钮完全看不到（截图箭头处空白）。用户选择「按钮 + 默认长度（推荐）」+「始终显示（推荐）」。

### 根因：SF Symbol 在 macOS 27 返回 nil
排查发现箭头按钮用的 `arrowtriangle.left.and.arrowtriangle.right` / `chevron.left.and.chevron.right` 在 macOS 27 上 `NSImage(systemSymbolName:)` 返回 nil → 状态项空白不可见。`arrow.left.and.right` 可用但语义不符。

### 更深一层：native assessment mode 在本机不可用
为查「整栏图标消失」做了多轮诊断：直接调 MenuBarClientCore 的 `MBAssessmentModeAssertion`（全放行 systemItems + 全部运行 bundleID）实测会把 Lantern 自己的箭头连同所有第三方图标一起隐藏，且 ad-hoc 签名下不可靠。结论：**禁用 native 引擎**，只保留 legacy 分隔条模式（可预测、可恢复）。

### 修改
- `MenuBarHiderService`：
  - 新增 `nativeEngineEnabled = false` 硬门禁；`start()` 只选 `.legacy`
  - 收起按钮改为**自绘模板图** `toggleImage(collapsed:)`：`NSBezierPath` 画双 chevron（«/»），`isTemplate = true` 跟随菜单栏深浅色；`toggleButtonLength = NSStatusItem.squareLength`
  - 分隔条默认长度 `defaultDividerWidth = 20pt`、范围 `6...80`，`dividerWidth` 持久化（`DefaultsKey.menuBarDividerWidth`），`applyDividerWidth()` 实时生效且折叠时不回弹
  - `buildItems` 顺序：箭头先建（最右）、分隔条后建（其左）；用户 cmd-拖图标决定左右归属
  - legacy `collapse()`：分隔条膨胀到 `max(500, min(widest*2, 10000))`；`expand()` 恢复默认长度；`updateToggleButton(animated:)` 切换图标
- `SapphireSettingsView.generalPage` 菜单栏卡片重写为「按钮 + 默认长度」文案：收起按钮标「始终显示」；分隔条默认长度滑块 + 恢复默认；收起范围说明（cmd-拖动、左侧收起）；附 native 禁用的诚实说明
- `Localizable.strings` 补 `menubar.toggle/collapse/expand` 三条
- `Tests/main.swift` ▶38 重写：断言 native 禁用、引擎为 legacy、自绘图 isTemplate + 尺寸 footprint、squareLength、默认 20pt + 持久化、折叠长度边界、无 native 断言、勾选列表空默认

### 验证
- `build.sh build release` EXIT=0；`run-tests.sh`：**1211 通过、0 失败**（本次 +6 条）
- `build.sh install release` 成功，进程 PID 56393 存活
- 诚实边界：本会话截图工具未渲染出图像内容 + 辅助功能权限被系统拒绝（-10004；登录会话 12-15 重启、分辨率 1920×1080→2560×1440），目视核对未能可靠完成；native 全放行断言已 activate→invalidate 复位菜单栏。正确性以编译 + 1211 测试 + 二进制符号 + 进程稳定为准

## 十九、按 Sapphire 菜单补全"敷衍页"为真实内容

### 背景
用户反馈：点击左侧很多菜单页只有标题+副标题+一两个开关（截图"外观"页仅 2 个 toggle + 大片空白），太敷衍。要求按 Sapphire 菜单逐页对比补全。核心不是功能逻辑缺失，而是**信息密度**：多数页走 `standardPage`，只渲染开关列表。

### 原则
只做真实生效的控件/数据，不堆假开关。Sapphire 外观页有刘海宽高、圆角、动画预设等十多项；Lantern 刘海引擎本就有这些参数，只是硬编码不可调。

### 修改
1. **外观页（样板，全真实可调）** — 新增 `Notch/NotchAppearance.swift`（持久化配置中心，UserDefaults + 范围 clamp + `geometryOverride` + 四套 spring 展示文案）。`NotchStateResolver` 接受 hover 缩放/闭合圆角/展开圆角/展开宽高参数；`NotchController.applyAppearance()` 实时重建 resolver + 切 spring + morph；`DynamicIslandService.applyAppearance()` 对外转发。设置页新增 `appearancePage`：刘海显示开关、展开宽度、自定义刘海尺寸（宽/高覆盖）、闭合/展开圆角、四套动画预设（利落/顺滑/弹性/舒缓）、悬停缩放，每项即时生效并持久化，带"恢复默认尺寸"。新增 `AppearanceSliderRow`/`AppearancePickerRow` 辅助控件。
2. **真实数据卡片** — 新增 `UI/SettingsLiveCards.swift`：共享 `MetricsSampler`（2 秒采样、引用计数启停）用 `SystemMetrics` 真值驱动 `LiveMetricsCard`(CPU/内存/网络上下行)、`LiveBatteryCard`(电量/充电/台式机降级)、`LiveWidgetPreviewCard`(槽位实时值)；`DockStateCard`/`InputStateCard` 用 `SystemDefaults.read` 真实读取 com.apple.dock / NSGlobalDomain 当前值；`WindowStateCard` 用 CGWindowList 读可见窗口数 + 前台 App。接入 `advancedSections` 的 monitoring/battery/widgets/dock/mouse/snapZones/systemEnhance 页。
3. 新文件注册进 `build.sh` 与 `run-tests.sh`。

### 关键排错
`NotchAppearance` 初版在 `@Published` 属性 didSet 里对自身赋值 clamp，导致 setter→didset→setter 无限递归、栈溢出 SIGSEGV（测试 ▶39 启动时崩溃）。崩溃报告栈帧确认后移除 didSet 自赋值，改为显式 `clampAll()`（load 末尾与测试调用），滑块层用 range 绑定保证不越界。修复后测试全过。

### 验证
- `build.sh build release` EXIT=0；`run-tests.sh`：**1239 通过、0 失败**（外观页 +28 条断言；含持久化往返、范围 clamp、resolver 真实消费参数、尺寸覆盖开关、spring 文案）
- `build.sh install release` 成功，正常启动进程 PID 91114 存活；当日 Lantern 崩溃报告 0 份
- 诚实边界：辅助功能权限被系统拒绝（-10004），截图时前台为其他 App，目视核对未可靠完成；正确性以编译 + 1239 测试 + 进程稳定为准
