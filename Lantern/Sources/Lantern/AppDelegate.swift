import AppKit
import SwiftUI

/// AppDelegate 负责应用生命周期管理：
/// 1. 注册 UserDefaults defaults
/// 2. 创建 StatusItem（菜单栏图标）
/// 3. 监听权限变更并触发对应 feature sync
/// 4. 面板窗口生命周期管理
final class AppDelegate: NSObject, NSApplicationDelegate {
    
    // MARK: - Singleton
    
    static let shared = AppDelegate()
    
    // MARK: - Properties
    
    /// StatusItemController 单例，管理菜单栏图标和面板
    lazy var statusItemController: StatusItemController = {
        let controller = StatusItemController()
        controller.appDelegate = self
        return controller
    }()
    
    /// 应用面板窗口（懒加载）
    private var panelWindow: NSWindow?

    /// Global click monitor: dismiss the panel when clicking outside it.
    private var outsideClickMonitor: Any?

    /// Notification observer token for the in-panel close button / Esc.
    private var closeObserver: Any?
    private var panelToggleObserver: Any?

    /// True only when the panel window actually exists and is on screen.
    /// Never derive this from persisted UserDefaults — a stale "true" from a
    /// previous launch made clicks call hidePanel() on a nil window, so the
    /// panel appeared impossible to open.
    var isPanelVisible: Bool {
        panelWindow?.isVisible ?? false
    }
    
    // MARK: - NSApplicationDelegate
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 注册默认值
        registerDefaults()
        
        // 创建菜单栏 StatusItem
        statusItemController.setup()
        
        // 设置菜单栏右键菜单（Quit 等）
        setupMainMenu()
        
        // Close button / Esc inside the panel posts a notification.
        closeObserver = NotificationCenter.default.addObserver(
            forName: .lanternClosePanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.hidePanel()
        }

        // Island right-click → open/toggle the panel (discoverability fallback
        // for MacBooks whose notch crowds the status item out of the menu bar).
        panelToggleObserver = NotificationCenter.default.addObserver(
            forName: .lanternTogglePanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.statusItemController.togglePanel()
        }

        // 注册服务实例到 FeatureRuntime
        registerServices()

        // Custom HUD overlay — hosts the volume HUD window for the whole session.
        HUDWindowController.shared.start()

        // Emoji floating picker panel.
        EmojiPanelWindowController.shared.start()
        
        // 同步 feature 状态到 UserDefaults
        FeatureRuntime.shared.syncFromDefaults()
        
        // 权限监控：Permissions.shared 在 init 里启动 2.5s 轮询。
        // 这里显式触碰一次，让首次检查发生在启动时刻（而不是等面板第一次
        // 打开才惰性初始化）——菜单栏 Agent 可能很久不开面板。
        _ = Permissions.shared
        
        Logger.info("Lantern launched — Bundle: \(Bundle.main.bundleIdentifier ?? "unknown")")

        // Headless verification hook: opens the settings window on launch.
        // Harmless in normal use (env var absent) and useful for screenshot
        // regression checks without clicking a crowded menu bar.
        let debugOpenSettings = UserDefaults.standard.bool(forKey: "lantern.debug.openSettings")
        if ProcessInfo.processInfo.environment["LANTERN_OPEN_SETTINGS"] == "1" ||
            ProcessInfo.processInfo.arguments.contains("--open-settings") ||
            debugOpenSettings {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.showPanel()
            }
        }
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 保持运行（作为菜单栏 Agent）
        return false
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 点击 Dock icon（如果用户手动拖出）时恢复面板
        if !flag {
            statusItemController.togglePanel()
        }
        return false
    }
    
    // MARK: - Private
    
    /// 注册所有 UserDefaults 默认值
    private func registerDefaults() {
        let defaults = UserDefaults.standard
        
        // Panel state
        defaults.register(defaults: [
            DefaultsKey.panelVisible.rawValue: false,
            DefaultsKey.panelPosition.rawValue: "center",
        ])
        
        // Feature flags (Phase 2 将扩展到这里)
        // 目前仅保留基础结构
    }
    
    /// 创建应用主菜单（含 Quit）
    private func setupMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: L("menu.about", "About Lantern"), action: nil, keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: L("ui.quit", "Quit Lantern"), action: #selector(NSApp.terminate), keyEquivalent: "q"))

        NSApp.mainMenu = NSMenu()
        let applicationsMenuItem = NSMenuItem(title: L("app.name", "Lantern"), action: nil, keyEquivalent: "")
        applicationsMenuItem.submenu = appMenu
        NSApp.mainMenu?.addItem(applicationsMenuItem)
    }
    
    /// 显示面板 —— 定位到菜单栏图标正下方，确保完整落在屏幕内
    func showPanel() {
        if let window = panelWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let panelSize = PanelLayout.fittedSize(in: visible)

        // Anchor below the status item when available; the pure helper
        // guarantees the result stays inside `visible` (off-screen regression).
        let buttonWindow = statusItemController.statusItemWindow
        let origin = PanelLayout.origin(
            in: visible,
            anchorMidX: buttonWindow?.frame.midX,
            anchorMinY: buttonWindow?.frame.minY
        )

        let contentRect = NSRect(origin: origin, size: panelSize)
        let hostingView = NSHostingView(rootView: SapphireSettingsView())

        // Sapphire opens a real, focusable settings window — not a
        // nonactivating menu-bar popover. Keep the old `panelWindow` storage
        // name to avoid touching the rest of the lifecycle code.
        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = Strings.appName.value
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        if #available(macOS 11.0, *) { window.titlebarSeparatorStyle = .none }
        window.isReleasedWhenClosed = false
        window.level = .normal
        // fullSizeContentView 下交通灯所在的 ~38pt 标题条由 window.backgroundColor
        // 绘制；用 clear 会透出后面的壁纸，让红黄绿按钮看起来悬浮。填成与面板渐变
        // 顶部一致的不透明深色，按钮所在区域就有实底，窗口圆角仍由系统裁剪。
        window.backgroundColor = NSColor(red: 0.04, green: 0.12, blue: 0.27, alpha: 1.0)
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 760, height: 520)
        window.contentView = hostingView
        // NSWindow adds a 32pt titlebar to the requested contentRect even with
        // fullSizeContentView. Force the outer frame to Sapphire's measured
        // 950×949 so the window geometry matches the reference.
        window.setFrame(contentRect, display: true)

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        panelWindow = window
        // A settings window must not dismiss on outside clicks; that
        // behaviour belonged to the old menu-bar popover.

        UserDefaults.standard.setValue(true, forKey: DefaultsKey.panelVisible.rawValue)
    }

    /// Dismiss the panel when the user clicks anywhere outside it — the
    /// expected behaviour for a menu-bar popover. Skip clicks on the status
    /// bar item itself: those go through togglePanel() and would double-fire.
    private func installOutsideClickMonitor() {
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, let window = self.panelWindow, window.isVisible else { return }
            let mouse = NSEvent.mouseLocation
            // Clicks in the menu bar (above the visible frame) are handled by
            // the status item action; ignore them here to avoid toggling twice.
            let screen = window.screen ?? NSScreen.main
            if let visibleMaxY = screen?.visibleFrame.maxY, mouse.y > visibleMaxY { return }
            if window.frame.contains(mouse) { return }
            self.hidePanel()
        }
    }

    private func removeOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }
    
    // MARK: - Service Registration
    
    private func registerServices() {
        let runtime = FeatureRuntime.shared

        // ── Stateful: real system effects on start/stop ─────────────

        // Power assertion — real IOKit sleep prevention.
        runtime.register(.keepAwake, service: KeepAwakeService(feature: .keepAwake), binding: {})

        // Clipboard history — real NSPasteboard polling.
        runtime.register(.clipboardHistory, service: ClipboardService(feature: .clipboardHistory), binding: {})

        // Paste as plain text — real pasteboard rich→plain rewrite.
        runtime.register(
            .pasteAsPlainText,
            service: PastePlainTextService(feature: .pasteAsPlainText),
            binding: {}
        )

        // iCloud clipboard sync — real NSUbiquitousKeyValueStore mirror.
        runtime.register(
            .syncClipboardAcrossDevices,
            service: ClipboardSyncService(feature: .syncClipboardAcrossDevices),
            binding: {}
        )

        // Dock preferences — real defaults writes + Dock restart.
        runtime.register(.autoHideDock, service: PreferenceToggleService(
            feature: .autoHideDock,
            on: { DockSettings.setAutoHide(true) },
            off: { DockSettings.setAutoHide(false) }
        ), binding: {})
        runtime.register(.minimizeOnClickDock, service: PreferenceToggleService(
            feature: .minimizeOnClickDock,
            on: { DockSettings.setMinimizeOnClick(true) },
            off: { DockSettings.setMinimizeOnClick(false) }
        ), binding: {})
        // Dock size toggle: on → larger tiles, off → system default (38).
        runtime.register(.dockSize, service: PreferenceToggleService(
            feature: .dockSize,
            on: { DockSettings.setSize(56) },
            off: { DockSettings.setSize(38) }
        ), binding: {})

        // Scroll direction — live inversion via event tap (no re-login needed,
        // and the user's system preference stays untouched).
        runtime.register(.invertScroll,
                         service: ScrollInversionService(feature: .invertScroll),
                         binding: {})

        // Pointer speed / key repeat — real defaults + open owning settings pane.
        runtime.register(.mouseSensitivity, service: PreferenceToggleService(
            feature: .mouseSensitivity,
            on: { _ = InputSettings.setPointerSpeed(1.5) },
            off: { _ = InputSettings.setPointerSpeed(1.0) }
        ), binding: {})
        runtime.register(.keyboardRepeatRate, service: PreferenceToggleService(
            feature: .keyboardRepeatRate,
            on: { InputSettings.setKeyRepeat(intervalMs: 2, initialMs: 15) },
            off: { InputSettings.setKeyRepeat(intervalMs: 6, initialMs: 25) }
        ), binding: {})
        // Double-click speed & cursor size have no public programmatic key:
        // honest behaviour is to open the owning settings pane.
        runtime.register(.doubleClickSpeed, service: PreferenceToggleService(
            feature: .doubleClickSpeed,
            on: { SettingsPane.mouse.open() },
            off: {}
        ), binding: {})
        runtime.register(.cursorSize, service: PreferenceToggleService(
            feature: .cursorSize,
            on: { SettingsPane.display.open() },
            off: {}
        ), binding: {})

        // Energy monitors — real Mach/IOKit telemetry.
        runtime.register(.cpuMonitor, service: EnergyMonitorService(feature: .cpuMonitor), binding: {})
        runtime.register(.memoryMonitor, service: EnergyMonitorService(feature: .memoryMonitor), binding: {})
        runtime.register(.networkMonitor, service: EnergyMonitorService(feature: .networkMonitor), binding: {})
        runtime.register(.batteryDisplay, service: EnergyMonitorService(feature: .batteryDisplay), binding: {})
        runtime.register(.gpuMonitor, service: EnergyMonitorService(feature: .gpuMonitor), binding: {})

        // Audio toggle — real Core Audio mute, persisted as state.
        let mixer = SoundMixerService(feature: .audioToggle)
        runtime.register(.audioToggle, service: mixer, binding: {})
        // Notification sound — real sound preference + open Sound pane.
        runtime.register(.notificationSound, service: PreferenceToggleService(
            feature: .notificationSound,
            on: { NSSound.beep(); SettingsPane.sound.open() },
            off: {}
        ), binding: {})
        // Volume mixer — real per-app audio list + per-app mute via process
        // taps (macOS 14.2+). Continuous per-app gain (aggregate + IOProc
        // mixdown) stays deferred — see journal design note.
        runtime.register(.volumeMixer,
                         service: PerAppAudioService(feature: .volumeMixer),
                         binding: {})

        // Tools: process killer / shredder / color picker / port control.
        runtime.register(.processKiller, service: ProcessKillerService(feature: .processKiller), binding: {})
        runtime.register(.fileShredder, service: FileShredderService(feature: .fileShredder), binding: {})
        runtime.register(.portControl, service: PreferenceToggleService(
            feature: .portControl,
            on: { _ = PortControlService.openNetworkSettings() },
            off: {}
        ), binding: {})

        // ── One-shot actions ───────────────────────────────────────

        let windows = WindowManagerService(feature: .windowMinimizeAll)
        runtime.register(.windowMinimizeAll, service: windows) { windows.minimizeAll() }
        runtime.register(.windowSwitchApp, service: windows) { windows.switchToNextApp() }
        runtime.register(.hideAllWindows, service: windows) { windows.hideAllWindows() }
        runtime.register(.forceQuitDialog, service: windows) { windows.openForceQuitDialog() }
        runtime.register(.windowSnap, service: windows) {
            self.showSnapMenu(using: windows)
        }

        let actionsMixer = SoundMixerService(feature: .soundMuteToggle)
        runtime.register(.soundVolumeUp, service: actionsMixer) { actionsMixer.increaseVolume() }
        runtime.register(.soundVolumeDown, service: actionsMixer) { actionsMixer.decreaseVolume() }
        runtime.register(.soundMuteToggle, service: actionsMixer) { actionsMixer.toggleMute() }

        // Music control — universal media keys (no TCC permission); the
        // same instance also owns now-playing polling that the island slot
        // drives via setRunning, so the panel and the island share one
        // controller.
        let music = MusicControllerService(feature: .musicPlayPause)
        runtime.register(.musicPlayPause, service: music) { music.playPause() }
        runtime.register(.musicNextTrack, service: music) { music.nextTrack() }
        runtime.register(.musicPrevTrack, service: music) { music.previousTrack() }

        // Input device select — real Core Audio, cycle to next device.
        let devicesMixer = SoundMixerService(feature: .inputDeviceSelect)
        runtime.register(.inputDeviceSelect, service: devicesMixer) {
            let devices = devicesMixer.inputDevices()
            guard !devices.isEmpty else { return }
            let current = devicesMixer.currentInputDeviceID()
            let index = devices.firstIndex { $0.id == current } ?? -1
            let next = devices[(index + 1) % devices.count]
            _ = devicesMixer.selectInputDevice(next.id)
        }

        // Colour picker action — open eyedropper, copy hex to clipboard.
        if #available(macOS 10.15, *) {
            let picker = ColorPickerService(feature: .colorPicker)
            runtime.register(.colorPicker, service: picker) {
                picker.pickAndCopyHex { _ in }
            }
        }

        // Eye break — 20-20-20 scheduled overlay; toggle starts the cycle.
        runtime.register(.eyeBreak, service: EyeBreakService.shared, binding: {})

        // Quick timer — state toggle gates the service; the three duration
        // buttons share one service instance and toggle cancel semantics.
        runtime.register(.quickTimer, service: QuickTimerService.shared, binding: {})

        // Focus session — toggle runs a 25-minute block on the island.
        runtime.register(.focusMode, service: FocusService.shared, binding: {})

        // Gemini Live — toggle connects/disconnects the Live session.
        runtime.register(.geminiLiveEnabled, service: GeminiLiveService.shared, binding: {})

        // Nearby share — Lantern-to-Lantern text over the LAN.
        runtime.register(.nearbyShare, service: NearbyShareService.shared, binding: {})
        runtime.register(.geminiLiveTalk, service: GeminiVoiceService.shared, binding: {})

        // Sapphire subsets — lock widgets, sound tester, notes capture.
        runtime.register(.lockScreenWidgets, service: LockScreenWidgetsService.shared, binding: {})
        runtime.register(.systemSounds, service: SystemSoundsService.shared, binding: {})
        runtime.register(.notesCapture, service: NotesCaptureService.shared) {
            NotesCaptureService.shared.capture()
        }
        // Face lock — webcam verification gates the panel when armed.
        runtime.register(.faceID, service: FaceIDService.shared, binding: {})
        runtime.register(.appLock, service: AppLockService.shared, binding: {})
        runtime.register(.bluetoothUnlock, service: BluetoothUnlockService.shared, binding: {})
        runtime.register(.hud, service: HUDService.shared, binding: {})
        runtime.register(.keyboardShortcuts, service: HotkeyService.shared, binding: {})
        runtime.register(.archives, service: ArchiveService.shared, binding: {})
        runtime.register(.emoji, service: EmojiService.shared, binding: {})
        runtime.register(.storage, service: StorageService.shared, binding: {})
        runtime.register(.mediaOptimizer, service: MediaOptimizerService.shared, binding: {})
        runtime.register(.menuBarHider, service: MenuBarHiderService.shared, binding: {})

        // Bluetooth radar — toggle runs a CoreBluetooth nearby scan.
        runtime.register(.bluetoothRadar, service: BluetoothRadarService.shared, binding: {})

        // File shelf — toggle shows the drag-and-drop shelf section.
        runtime.register(.fileShelf, service: FileShelfService.shared, binding: {})

        // Download watch — toggle polls ~/Downloads every 2 seconds.
        runtime.register(.downloadMonitor, service: DownloadMonitorService.shared, binding: {})

        // Quick launch — six preset app launch actions share one service.
        runtime.register(.launchSafari, service: QuickLaunchService.shared) {
            QuickLaunchService.launch(.launchSafari)
        }
        runtime.register(.launchTerminal, service: QuickLaunchService.shared) {
            QuickLaunchService.launch(.launchTerminal)
        }
        runtime.register(.launchNotes, service: QuickLaunchService.shared) {
            QuickLaunchService.launch(.launchNotes)
        }
        runtime.register(.launchCalculator, service: QuickLaunchService.shared) {
            QuickLaunchService.launch(.launchCalculator)
        }
        runtime.register(.launchCalendar, service: QuickLaunchService.shared) {
            QuickLaunchService.launch(.launchCalendar)
        }
        runtime.register(.launchMail, service: QuickLaunchService.shared) {
            QuickLaunchService.launch(.launchMail)
        }
        runtime.register(.timerStart5, service: QuickTimerService.shared) {
            FeatureRuntime.shared.activateIfNeeded(.quickTimer)
            QuickTimerService.shared.start(minutes: 5)
        }
        runtime.register(.timerStart10, service: QuickTimerService.shared) {
            FeatureRuntime.shared.activateIfNeeded(.quickTimer)
            QuickTimerService.shared.start(minutes: 10)
        }
        runtime.register(.timerStart25, service: QuickTimerService.shared) {
            FeatureRuntime.shared.activateIfNeeded(.quickTimer)
            QuickTimerService.shared.start(minutes: 25)
        }

        // Process killer — real app list via a menu, terminate on selection.
        runtime.register(.processKiller, service: ProcessKillerService(feature: .processKiller)) {
            self.showProcessKillerMenu()
        }

        // File shredder — pick files and securely overwrite+delete them.
        runtime.register(.fileShredder, service: FileShredderService(feature: .fileShredder)) {
            self.shredFilesWithPanel()
        }

        // Dynamic Island — one service owns the floating window; the content
        // switches are plain defaults toggles the island face observes.
        runtime.register(.dynamicIslandEnabled,
                         service: DynamicIslandService(feature: .dynamicIslandEnabled),
                         binding: {})
        runtime.register(.dynamicIslandShowCPU, service: PreferenceToggleService(
            feature: .dynamicIslandShowCPU,
            on: { UserDefaults.standard.set(true, forKey: DefaultsKey.islandShowCPU.rawValue) },
            off: { UserDefaults.standard.set(false, forKey: DefaultsKey.islandShowCPU.rawValue) }
        ), binding: {})
        runtime.register(.dynamicIslandShowBattery, service: PreferenceToggleService(
            feature: .dynamicIslandShowBattery,
            on: { UserDefaults.standard.set(true, forKey: DefaultsKey.islandShowBattery.rawValue) },
            off: { UserDefaults.standard.set(false, forKey: DefaultsKey.islandShowBattery.rawValue) }
        ), binding: {})
        for (feature, key) in [
            (AppFeature.dynamicIslandShowVolume, DefaultsKey.islandShowVolume),
            (AppFeature.dynamicIslandShowTime, DefaultsKey.islandShowTime),
            (AppFeature.dynamicIslandShowDate, DefaultsKey.islandShowDate),
            (AppFeature.dynamicIslandShowMemory, DefaultsKey.islandShowMemory),
            (AppFeature.dynamicIslandShowNetwork, DefaultsKey.islandShowNetwork),
            (AppFeature.dynamicIslandShowWeather, DefaultsKey.islandShowWeather),
            (AppFeature.dynamicIslandShowMusic, DefaultsKey.islandShowMusic),
            (AppFeature.dynamicIslandShowNextEvent, DefaultsKey.islandShowNextEvent),
            (AppFeature.dynamicIslandShowGemini, DefaultsKey.islandShowGemini),
            (AppFeature.geminiScreenFrames, DefaultsKey.geminiScreenFrames),
        ] {
            runtime.register(feature, service: PreferenceToggleService(
                feature: feature,
                on: { UserDefaults.standard.set(true, forKey: key.rawValue) },
                off: { UserDefaults.standard.set(false, forKey: key.rawValue) }
            ), binding: {})
        }
    }
    
    // MARK: - Tool actions

    /// Show a real menu of running apps; selecting one terminates it.
    private func showProcessKillerMenu() {
        let menu = NSMenu()
        let processes = ProcessKillerService.runningApps().prefix(40)
        for proc in processes {
            let item = NSMenuItem(title: "\(proc.name) (\(proc.pid))", action: #selector(killProcess(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = proc.pid
            menu.addItem(item)
        }
        if menu.items.isEmpty {
            menu.addItem(NSMenuItem(title: L("tool.noApps", "No running apps"), action: nil, keyEquivalent: ""))
        }
        // Anchor the menu just below the status item.
        let anchor = statusItemController.statusItemWindow?.frame.origin ?? NSPoint(x: 100, y: 800)
        menu.popUp(positioning: nil, at: anchor, in: nil)
    }

    @objc private func killProcess(_ sender: NSMenuItem) {
        guard let pid = sender.representedObject as? Int32 else { return }
        _ = ProcessKillerService.terminate(pid: pid, force: false)
    }

    /// Four-way window snap — one action button opens a localized direction menu.
    private func showSnapMenu(using windows: WindowManagerService) {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: L("snap.menuTitle", "Snap Window To"), action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        for target in SnapTarget.allCases {
            let item = NSMenuItem(title: target.localizedName,
                                  action: #selector(snapWindow(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = (windows, target)
            menu.addItem(item)
        }
        let anchor = statusItemController.statusItemWindow?.frame.origin ?? NSPoint(x: 100, y: 800)
        menu.popUp(positioning: nil, at: anchor, in: nil)
    }

    @objc private func snapWindow(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? (WindowManagerService, SnapTarget) else { return }
        payload.0.snapFrontWindow(payload.1)
    }

    /// Open a file chooser, then securely overwrite and delete the selection.
    private func shredFilesWithPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = L("tool.shred", "Shred")
        panel.message = L("tool.shredMessage", "Select files to securely overwrite and delete")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            try? FileShredderService.shred(path: url.path)
        }
    }

    /// 隐藏面板
    func hidePanel() {
        removeOutsideClickMonitor()
        panelWindow?.close()
        panelWindow = nil
        
        UserDefaults.standard.setValue(false, forKey: DefaultsKey.panelVisible.rawValue)
    }
}

// MARK: - Logger

private enum Logger {
    static func info(_ message: String) {
        #if DEBUG
        print("[Lantern] \(message)")
        #endif
    }
}
