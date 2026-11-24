// MenuPanelView.swift — Main SwiftUI panel view

import SwiftUI

struct MenuPanelView: View {
    @StateObject private var runtime = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var updateChecker = UpdateChecker.shared
    @State private var selectedTab: FeatureGroup = .windowsDock
    @State private var showSettings = false
    @State private var showAgent = false
    /// Increment on in-app language change so every Text/Button re-evaluates L().
    @State private var languageTick = 0

    var body: some View {
        VStack(spacing: 0) {
            panelHeader
            tabBar

            // Single content view driven by selectedTab. No nested TabView —
            // the earlier version stacked a custom tab bar AND a native
            // TabView(.tabItem), which rendered two rows and squeezed the
            // labels together ("Windows & DockMouse & Keyboard").
            groupContent(selectedTab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            panelFooter
        }
        .frame(width: PanelLayout.panelSize.width, height: PanelLayout.panelSize.height)
        .background(PanelSurface.background)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(PanelSurface.border, lineWidth: 1)
        )
        .preferredColorScheme(.dark)
        // Esc closes the panel. onExitCommand is the macOS SwiftUI hook for Escape.
        .onExitCommand {
            NotificationCenter.default.post(name: .lanternClosePanel, object: nil)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(permissions)
        }
        .sheet(isPresented: $showAgent) {
            AgentView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanternLanguageChanged)) { _ in
            languageTick += 1
        }
        .onAppear {
            // Cheap background update probe whenever the panel opens;
            // failures stay silent (lastError is only surfaced in Settings).
            updateChecker.checkForUpdate()
        }
        .id(languageTick)
    }

    // MARK: - Header

    private var panelHeader: some View {
        HStack(spacing: 10) {
            Text(Strings.appName.value)
                .font(.headline)
                .foregroundStyle(PanelSurface.title)

            Spacer()

            // Permission indicator — tappable to open the relevant settings
            if let deniedPerm = Permissions.deniedPermission {
                Button {
                    permissions.request(deniedPerm)
                } label: {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help(String(format: L("hint.permissionRequired", "%@ permission required — click to grant"),
                             deniedPerm.humanReadableName))
            }

            Button {
                showAgent = true
            } label: {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelSurface.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help(L("agent.title", "岛灵"))

            Button {
                NotificationCenter.default.post(name: .notchisleOpenSettings, object: nil)
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelSurface.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help(L("ui.settings", "Settings"))

            // Close button — the panel is a borderless NSPanel with no titlebar
            // controls, so without this there was no in-panel way to dismiss it.
            Button {
                NotificationCenter.default.post(name: .lanternClosePanel, object: nil)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(PanelSurface.secondary)
            }
            .buttonStyle(.plain)
            .help(L("hint.closePanel", "Close panel (Esc)"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(PanelSurface.headerBackground)
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(FeatureGroup.allCases, id: \.self) { group in
                TabButton(
                    isSelected: selectedTab == group,
                    icon: group.icon,
                    label: group.shortLabel
                ) {
                    withAnimation(.easeOut(duration: 0.15)) { selectedTab = group }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(PanelSurface.tabBarBackground)
        .overlay(
            Divider().foregroundColor(PanelSurface.separator),
            alignment: .bottom
        )
    }

    // MARK: - Group Content

    private func groupContent(_ group: FeatureGroup) -> some View {
        let features = runtime.orderedFeatures(in: group)
        return Group {
            if features.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundStyle(PanelSurface.tertiary)
                    Text(L("ui.emptyGroup", "No features in this group"))
                        .font(.caption)
                        .foregroundStyle(PanelSurface.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        // Clipboard tab gains a live history list above the
                        // feature rows — the collected entries were previously
                        // invisible to the user. Observed so new captures
                        // re-render the list live.
                        if group == .clipboard, let clipboard = ClipboardService.shared {
                            ClipboardHistorySection(service: clipboard)
                        }
                        if group == .clipboard, runtime.activeFeatures.contains(.nearbyShare) {
                            NearbySection()
                        }
                        if group == .sound, let perApp = PerAppAudioService.shared {
                            PerAppAudioSection(service: perApp)
                        }
                        if group == .tools {
                            GeminiSection(service: GeminiLiveService.shared)
                        }
                        if group == .tools {
                            FaceIDSection(service: FaceIDService.shared)
                        }
                        if group == .tools, runtime.activeFeatures.contains(.systemSounds) {
                            SystemSoundsSection(service: SystemSoundsService.shared)
                        }
                        if group == .tools {
                            NotesFeedbackView(service: NotesCaptureService.shared)
                        }
                        ForEach(features, id: \.self) { feature in
                            FeatureRow(feature: feature)
                        }
                    }
                    .padding(14)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .id(group) // reset scroll position when switching tabs
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selectedTab)
    }

    // MARK: - Footer

    private var panelFooter: some View {
        HStack(spacing: 12) {
            Text(String(format: L("ui.version", "NotchIsle v%@"), MenuPanelView.appVersion))
                .font(.caption2)
                .foregroundStyle(PanelSurface.tertiary)

            // Update-available pill — appears only when the GitHub Release
            // tag is strictly newer than this bundle.
            if updateChecker.hasUpdate {
                Button {
                    updateChecker.openReleasePage()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption2)
                        if let latest = updateChecker.latestVersion {
                            Text(latest).font(.caption2)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.accentColor))
                }
                .buttonStyle(.plain)
                .help(L("update.openRelease", "Open release page"))
            }

            Spacer()

            Button(action: openGitHub) {
                Image(systemName: "link.circle")
                    .foregroundStyle(PanelSurface.secondary)
            }
            .buttonStyle(.plain)
            .help(L("hint.viewSource", "View source on GitHub"))

            Button(action: quitApp) {
                Image(systemName: "power")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .help(L("ui.quit", "Quit NotchIsle"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(PanelSurface.footerBackground)
    }

    // MARK: - Version / Actions

    /// Read the real bundled version instead of a hard-coded string.
    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (short, build) {
        case let (s?, b?): return "\(s) (\(b))"
        case let (s?, nil): return s
        case (nil, let b?): return "build \(b)"
        default: return "dev"
        }
    }

    private func openGitHub() {
        if let url = URL(string: "https://github.com/daoyking/lantern") {
            NSWorkspace.shared.open(url)
        }
    }

    private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Notifications

extension Notification.Name {
    /// Posted when the panel's close button / Esc is pressed; AppDelegate
    /// listens and calls hidePanel().
    static let lanternClosePanel = Notification.Name("lanternClosePanel")
    static let notchisleOpenSettings = Notification.Name("notchisleOpenSettings")
}

// MARK: - Supporting Views

struct TabButton: View {
    let isSelected: Bool
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                Text(label)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? PanelSurface.accent : PanelSurface.secondary)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? PanelSurface.selectedTabBackground : Color.clear)
            }
            .scaleEffect(isSelected ? 1.0 : 0.98)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
        .help(label)
    }
}

struct FeatureRow: View {
    let feature: AppFeature
    @StateObject private var runtime = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @State private var isHovering = false

    private var metadata: FeatureMetadata {
        FeatureCatalog.shared.metadata(for: feature)
    }

    private var requiredPermission: PermissionType? {
        guard let perm = metadata.requiresPermission, perm != .none else { return nil }
        return perm
    }

    private var permissionGranted: Bool {
        guard let perm = requiredPermission else { return true }
        return permissions.isGranted(perm)
    }

    private var isLocked: Bool { !permissionGranted }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(feature.displayName)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(PanelSurface.primary)

                    // Lock = this needs a macOS permission the user hasn't granted.
                    // Tap it to open the relevant System Settings pane.
                    if isLocked, let perm = requiredPermission {
                        Button {
                            permissions.request(perm)
                        } label: {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                        .help(String(format: L("hint.needsPermission", "Needs %@ permission — click to grant"),
                                     perm.humanReadableName))
                    }

                    // Honest implementation badge so users can tell real
                    // integrations from demos and placeholders.
                    if !metadata.implementation.localizedBadge.isEmpty {
                        Text(metadata.implementation.localizedBadge)
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(metadata.implementation == .simulated ? .orange : PanelSurface.secondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(metadata.implementation == .simulated
                                          ? Color.orange.opacity(0.15)
                                          : Color.white.opacity(0.08))
                            )
                    }
                }
                Text(feature.descriptionText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PanelSurface.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            // One-shot actions render as a circular icon button (Sapphire
            // CircleIconButtonStyle); stateful features as a switch.
            // Permission gating lives in FeatureRuntime — a click on a
            // locked row asks for the permission instead of running an
            // action that would silently fail.
            if metadata.isAction {
                Button {
                    runtime.performAction(feature)
                } label: {
                    Image(systemName: "arrow.right")
                }
                .buttonStyle(CircleIconButtonStyle(
                    type: isLocked ? .normal : .prominent,
                    size: .small
                ))
                .help(isLocked
                      ? String(format: L("hint.needsPermission", "Needs %@ permission — click to grant"),
                               requiredPermission?.humanReadableName ?? "")
                      : L("ui.runNow", "Run now"))
            } else {
                SapphireSwitch(isOn: Binding(
                    get: { runtime.activeFeatures.contains(feature) },
                    set: { _ in runtime.toggle(feature) }
                ))
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .roundedCard(
            fill: Color.white.opacity(isHovering ? 0.11 : 0.08),
            cornerRadius: 12,
            stroke: PanelSurface.cardBorder
        )
        .onHover { hovering in
            isHovering = hovering
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovering)
    }
}

// MARK: - Clipboard History

/// Live clipboard history list shown at the top of the Clipboard tab.
/// Reads the shared ClipboardService registered at launch; nothing renders
/// before registration, and a hint replaces the list until the feature's
/// switch is on (collection only runs while the service is started).
struct ClipboardHistorySection: View {
    @ObservedObject var service: ClipboardService
    @StateObject private var runtime = FeatureRuntime.shared
    @State private var copiedItemID: UUID?

    private var isActive: Bool { runtime.activeFeatures.contains(.clipboardHistory) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "clipboard")
                    .font(.caption)
                    .foregroundStyle(PanelSurface.accent)
                Text(L("clipboard.history.title", "Clipboard History"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                if !service.history.isEmpty {
                    Button {
                        service.clearHistory()
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(PanelSurface.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help(L("clipboard.history.clear", "Clear history"))
                }
            }

            if !isActive {
                Text(L("clipboard.history.hintOff",
                       "Turn on the switch below to start recording"))
                    .font(.caption2)
                    .foregroundStyle(PanelSurface.tertiary)
            } else if service.history.isEmpty {
                Text(L("clipboard.history.empty",
                       "Copy anything anywhere — it will show up here"))
                    .font(.caption2)
                    .foregroundStyle(PanelSurface.tertiary)
            } else {
                ForEach(Array(service.history.prefix(8))) { item in
                    ClipboardHistoryRow(
                        item: item,
                        copied: copiedItemID == item.id
                    ) {
                        service.copy(item)
                        copiedItemID = item.id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            if copiedItemID == item.id { copiedItemID = nil }
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(PanelSurface.cardBorder, lineWidth: 1)
        )
    }
}

/// One tappable history entry: click copies the content back to the
/// clipboard (the standard restore behaviour of history managers).
struct ClipboardHistoryRow: View {
    let item: ClipboardItem
    let copied: Bool
    let action: () -> Void

    private static let relativeTime: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private var typeIcon: String {
        switch item.type {
        case .string: return "doc.plaintext"
        case .url: return "link"
        case .image: return "photo"
        case .fileURL: return "folder"
        case .rtfd: return "doc.richtext"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: copied ? "checkmark.circle.fill" : typeIcon)
                    .font(.caption)
                    .foregroundStyle(copied ? .green : PanelSurface.tertiary)
                    .frame(width: 16)

                Text(item.content)
                    .font(.caption)
                    .foregroundStyle(PanelSurface.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Text(Self.relativeTime.localizedString(for: item.timestamp, relativeTo: Date()))
                    .font(.caption2)
                    .foregroundStyle(PanelSurface.tertiary)
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(copied ? 0.12 : 0.04))
            )
        }
        .buttonStyle(.plain)
        .help(L("clipboard.history.copyBack", "Copy back to clipboard"))
    }
}

// MARK: - Sapphire 开关

/// Sapphire 的开关是 54×24 的扁胶囊（比系统 switch 更宽更扁）。
/// 这里用 44×24 贴近面板信息密度，选中态填品牌蓝。
struct SapphireSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                isOn.toggle()
            }
        } label: {
            Capsule()
                .fill(isOn ? PanelSurface.accent : Color.white.opacity(0.16))
                .frame(width: 44, height: 24)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                }
        }
        .buttonStyle(.plain)
        .contentShape(Capsule())
    }
}

// MARK: - Panel Styling

enum PanelSurface {
    // Sapphire 外壳配色（实测候选 #5B9EFF 为主色）：近黑底 + 白 6% 卡片 +
    // 白 12% 描边，滑块/开关填充品牌蓝。
    static var background: Color { Color(red: 0.09, green: 0.09, blue: 0.11) }
    static var headerBackground: Color { Color(red: 0.11, green: 0.11, blue: 0.13) }
    static var tabBarBackground: Color { Color(red: 0.10, green: 0.10, blue: 0.12) }
    static var footerBackground: Color { Color(red: 0.11, green: 0.11, blue: 0.13) }
    static var cardBackground: Color { Color.white.opacity(0.06) }
    static var selectedTabBackground: Color { accent.opacity(0.18) }
    static var primary: Color { .white }
    static var secondary: Color { .white.opacity(0.60) }
    static var tertiary: Color { .white.opacity(0.38) }
    static var accent: Color { Color(red: 0.357, green: 0.620, blue: 1.0) } // #5B9EFF
    static var accentAlt: Color { Color(red: 0.749, green: 0.482, blue: 1.0) } // #BF7BFF
    static var border: Color { .white.opacity(0.10) }
    static var cardBorder: Color { .white.opacity(0.08) }
    static var separator: Color { .white.opacity(0.08) }
    static var title: Color { .white }
}

// MARK: - Sapphire-style primitives

/// Sapphire's RoundedCard: fill + continuous-corner clip + 1 pt stroke.
/// Continuous curvature is the signature softness of Sapphire cards.
extension View {
    func roundedCard(
        fill: Color,
        cornerRadius: CGFloat,
        stroke: Color,
        lineWidth: CGFloat = 1
    ) -> some View {
        background(fill)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(stroke, lineWidth: lineWidth)
            )
    }
}

/// Sapphire's circular icon button: 32/36 pt circle, springy press-down.
/// prominent = accent fill, normal = translucent chip, destructive = red.
struct CircleIconButtonStyle: ButtonStyle {
    enum Size { case regular, small }

    var type: ModernButtonType
    var size: Size = .regular

    enum ModernButtonType {
        case prominent, normal, destructive
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size == .small ? 13 : 15, weight: .semibold))
            .foregroundColor(type == .normal ? .white.opacity(0.85) : .white)
            .frame(width: diameter, height: diameter)
            .background(backgroundColor)
            .clipShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.9 : 1.0)
            .animation(
                .spring(response: 0.3, dampingFraction: 0.7),
                value: configuration.isPressed
            )
    }

    private var diameter: CGFloat { size == .small ? 28 : 34 }

    private var backgroundColor: Color {
        switch type {
        case .prominent: return Color.accentColor
        case .normal: return Color.white.opacity(0.18)
        case .destructive: return .red
        }
    }
}

// MARK: - Per-app audio (sound tab)

/// Live per-app audio list: which apps emit sound, mute each individually.
/// Passive enumeration costs nothing; muting creates/destroys one process tap.
struct PerAppAudioSection: View {
    @ObservedObject var service: PerAppAudioService
    @StateObject private var runtime = FeatureRuntime.shared

    private var isActive: Bool { runtime.activeFeatures.contains(.volumeMixer) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "speaker.wave.2")
                    .font(.caption)
                    .foregroundStyle(PanelSurface.accent)
                Text(L("perapp.title", "Per-app audio"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Text("\(service.apps.count)")
                    .font(.caption2)
                    .foregroundStyle(PanelSurface.tertiary)
            }

            if !isActive {
                Text(L("perapp.hint.off",
                       "Turn on Volume Mixer to see which apps are playing sound"))
                    .font(.caption)
                    .foregroundStyle(PanelSurface.tertiary)
                    .padding(.vertical, 2)
            } else if service.apps.isEmpty {
                Text(L("perapp.empty", "No app is playing audio right now"))
                    .font(.caption)
                    .foregroundStyle(PanelSurface.tertiary)
                    .padding(.vertical, 2)
            } else {
                ForEach(service.apps) { app in
                    PerAppAudioRow(app: app, service: service)
                }
            }
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.cardBorder, lineWidth: 1)
        )
    }
}

struct PerAppAudioRow: View {
    let app: AudioApp
    @ObservedObject var service: PerAppAudioService

    private var muted: Bool { service.isMuted(app.pid) }

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let running = NSRunningApplication(processIdentifier: app.pid) {
                    Image(nsImage: running.icon ?? NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: "app.dashed")
                        .font(.caption)
                }
            }
            .frame(width: 16, height: 16)

            Text(app.name)
                .font(.caption)
                .foregroundStyle(muted ? PanelSurface.tertiary : PanelSurface.primary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            if app.isRunningOutput && !muted {
                Image(systemName: "waveform")
                    .font(.caption2)
                    .foregroundStyle(.green)
                    .help(L("perapp.playing", "Playing audio"))
            }

            Button {
                service.toggleMute(app)
            } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.caption)
                    .foregroundStyle(muted ? Color.orange : PanelSurface.secondary)
            }
            .buttonStyle(.plain)
            .help(muted ? L("perapp.unmute", "Unmute this app")
                        : L("perapp.mute", "Mute this app"))
        }
    }
}


// MARK: - File Shelf Section (drag-and-drop, common checklist #3)

struct FileShelfSection: View {
    @ObservedObject var service: FileShelfService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L("shelf.title", "File Shelf"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                if !service.items.isEmpty {
                    Button {
                        service.clear()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(PanelSurface.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help(L("ui.clear", "Clear"))
                }
            }
            if service.items.isEmpty {
                Text(L("shelf.empty", "Drop files here"))
                    .font(.system(size: 11))
                    .foregroundStyle(PanelSurface.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(PanelSurface.cardBackground)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4]))
                            .foregroundStyle(PanelSurface.tertiary)
                    )
            } else {
                ForEach(service.items) { item in
                    ShelfRow(service: service, item: item)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PanelSurface.cardBackground)
        .cornerRadius(8)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            var handled = false
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { service.add(url: url) }
                }
                handled = true
            }
            return handled
        }
    }
}

struct ShelfRow: View {
    @ObservedObject var service: FileShelfService
    let item: ShelfItem

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc")
                .font(.system(size: 11))
                .foregroundStyle(PanelSurface.accent)
            Text(item.name)
                .font(.system(size: 11))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(PanelSurface.primary)
            Spacer()
            Button {
                service.reveal(item.id)
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
            }
            .buttonStyle(.plain)
            .help(L("shelf.reveal", "Reveal in Finder"))
            Button {
                service.remove(item.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9))
                    .foregroundStyle(PanelSurface.tertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { service.open(item.id) }
    }
}

// MARK: - Downloads Section (common checklist #7)

struct DownloadsSection: View {
    @ObservedObject var service: DownloadMonitorService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("downloads.title", "Recent Downloads"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PanelSurface.secondary)
            if service.items.isEmpty {
                Text(L("downloads.empty", "No downloads in 24h"))
                    .font(.system(size: 11))
                    .foregroundStyle(PanelSurface.tertiary)
            } else {
                ForEach(service.items) { item in
                    DownloadRow(service: service, item: item)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PanelSurface.cardBackground)
        .cornerRadius(8)
    }
}

struct DownloadRow: View {
    @ObservedObject var service: DownloadMonitorService
    let item: DownloadItem

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.isPartial ? "arrow.down.circle" : "doc.fill")
                .font(.system(size: 11))
                .foregroundStyle(item.isPartial ? Color.orange : PanelSurface.accent)
            Text(item.name)
                .font(.system(size: 11))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(PanelSurface.primary)
            Spacer()
            if item.isPartial {
                Text(L("downloads.partial", "downloading"))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.orange)
            } else {
                Text(DownloadMonitorService.formatSize(item.sizeBytes))
                    .font(.system(size: 9))
                    .foregroundStyle(PanelSurface.tertiary)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture { service.reveal(item) }
    }
}


// MARK: - Bluetooth Radar Section (common checklist #16)

struct BluetoothRadarSection: View {
    @ObservedObject var service: BluetoothRadarService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L("radar.title", "Bluetooth Radar"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Button {
                    service.rescan()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.secondary)
                }
                .buttonStyle(.plain)
                .help(L("radar.rescan", "Rescan"))
            }
            if service.radioOn == false {
                Text(L("radar.off", "Bluetooth is off"))
                    .font(.system(size: 11))
                    .foregroundStyle(PanelSurface.tertiary)
            } else if service.entries.isEmpty {
                Text(L("radar.empty", "Scanning, no devices nearby"))
                    .font(.system(size: 11))
                    .foregroundStyle(PanelSurface.tertiary)
            } else {
                ForEach(service.entries) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 11))
                            .foregroundStyle(PanelSurface.accent)
                        Text(entry.name)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(PanelSurface.primary)
                        Spacer()
                        Text("\(entry.rssi) dBm")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(entry.rssi > -70 ? Color.green : PanelSurface.tertiary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PanelSurface.cardBackground)
        .cornerRadius(8)
    }
}


// MARK: - Face Lock (Sapphire FaceID subset)

/// Enrollment status + register/erase controls for the panel lock.
struct FaceIDSection: View {
    @ObservedObject var service: FaceIDService
    @State private var hasProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "faceid")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("faceid.section.title", "Face Lock"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(hasProfile
                     ? L("faceid.section.enrolled", "Enrolled")
                     : L("faceid.section.notEnrolled", "Not enrolled"))
                    .font(.system(size: 10))
                    .foregroundStyle(hasProfile ? Color.green : PanelSurface.tertiary)
            }
            Text(L("faceid.section.hint", "When enabled and enrolled, opening this panel asks for your face."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)
            HStack(spacing: 8) {
                Button {
                    service.presentEnrollment(onDone: { hasProfile = FaceIDService.shared.store.hasProfile })
                    hasProfile = FaceIDService.shared.store.hasProfile
                } label: {
                    Text(hasProfile
                         ? L("faceid.section.reenroll", "Re-enroll")
                         : L("faceid.section.enroll", "Enroll Face"))
                        .font(.system(size: 11, weight: .medium))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background(PanelSurface.selectedTabBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                if hasProfile {
                    Button(role: .destructive) {
                        service.eraseProfile()
                        hasProfile = false
                    } label: {
                        Text(L("faceid.section.erase", "Erase"))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.vertical, 5)
                            .padding(.horizontal, 10)
                            .background(PanelSurface.selectedTabBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.cardBorder, lineWidth: 1)
        )
        .onAppear { hasProfile = service.store.hasProfile }
    }
}

// MARK: - System sound tester (Sapphire subset)

/// Grid of play buttons for the classic macOS alert sounds.
struct SystemSoundsSection: View {
    @ObservedObject var service: SystemSoundsService

    private let columns = [GridItem(.adaptive(minimum: 78), spacing: 6)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "speaker.wave.2")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("sounds.title", "System Sounds"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let last = service.lastPlayed {
                    Text(last)
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.tertiary)
                }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(SystemSoundsService.soundNames, id: \.self) { name in
                    Button {
                        service.play(name)
                    } label: {
                        Text(name)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(PanelSurface.selectedTabBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(name)
                }
            }
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.cardBorder, lineWidth: 1)
        )
    }
}

// MARK: - Clipboard → Notes feedback line

struct NotesFeedbackView: View {
    @ObservedObject var service: NotesCaptureService

    var body: some View {
        Group {
            if let title = service.lastResult {
                HStack(spacing: 6) {
                    Image(systemName: "note.text")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PanelSurface.accent)
                    Text(title)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }
        }
    }
}

// MARK: - Gemini Live (M1: text turns)

/// API-key entry, connection state, text input and reply area. Lives at the
/// top of the Tools tab; the feature toggle itself drives the connection.
struct GeminiSection: View {
    @ObservedObject var service: GeminiLiveService
    @StateObject private var runtime = FeatureRuntime.shared
    @AppStorage(DefaultsKey.geminiAPIKey.rawValue) private var storedKey = ""
    @State private var draftKey = ""
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: service.voiceMode ? "waveform" : "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(service.voiceMode ? Color.cyan : PanelSurface.accent)
                Text(service.voiceMode
                     ? L("gemini.voice.on", "Voice mode — just talk")
                     : L("feature.geminiLiveEnabled.name", "Gemini Live"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                stateBadge
            }

            if storedKey.isEmpty {
                hintBox
            } else if service.voiceMode {
                replyArea
            } else {
                replyArea
                inputRow
            }
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.cardBorder, lineWidth: 1)
        )
    }

    private var stateBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(stateColor)
                .frame(width: 6, height: 6)
            Text(stateLabel)
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)
        }
    }

    private var stateColor: Color {
        switch service.sessionState {
        case .open: return .green
        case .connecting: return .orange
        case .idle: return PanelSurface.tertiary
        case .closed: return .red
        }
    }

    private var stateLabel: String {
        switch service.sessionState {
        case .open: return L("gemini.state.open", "Connected")
        case .connecting: return L("gemini.state.connecting", "Connecting…")
        case .idle: return L("gemini.state.closed", "Disconnected")
        case .closed: return L("gemini.state.closed", "Disconnected")
        }
    }

    private var hintBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("gemini.key.hint", "Paste a Google AI Studio API key (stored in plain text on this Mac)"))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.secondary)
            Text(L("gemini.key.missing", "Get a free key at aistudio.google.com"))
                .font(.system(size: 9))
                .foregroundStyle(PanelSurface.tertiary)
            HStack(spacing: 6) {
                SecureField("", text: $draftKey)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(6)
                    .background(Color.white.opacity(0.06))
                    .cornerRadius(6)
                Button(L("gemini.key.save", "Save")) {
                    storedKey = draftKey
                    draftKey = ""
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PanelSurface.accent)
                .disabled(draftKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var replyArea: some View {
        let text: String = {
            if !service.streamingReply.isEmpty { return service.streamingReply }
            if let last = service.lastReply { return last }
            return L("gemini.empty", "No conversation yet")
        }()
        return Text(text)
            .font(.system(size: 11))
            .foregroundStyle(service.lastReply == nil && service.streamingReply.isEmpty
                             ? PanelSurface.tertiary : PanelSurface.primary)
            .lineLimit(4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inputRow: some View {
        HStack(spacing: 6) {
            TextField(L("gemini.placeholder", "Ask something…"), text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .padding(6)
                .background(Color.white.opacity(0.06))
                .cornerRadius(6)
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(PanelSurface.accent)
            .disabled(!service.isOpen || draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func send() {
        service.send(draft)
        draft = ""
    }
}


// MARK: - Nearby Share (NotchIsle↔NotchIsle text over LAN)

struct NearbySection: View {
    @StateObject private var service = NearbyShareService.shared
    @State private var copiedTick = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "personalhotspot")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("feature.nearbyShare.name", "Nearby Share"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(service.peers.count)")
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.tertiary)
            }

            if service.peers.isEmpty {
                Text(L("nearby.hint.empty", "Looking for other NotchIsle devices on this network…"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.tertiary)
            } else {
                ForEach(service.peers) { peer in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text(peer.name)
                            .font(.system(size: 11))
                            .foregroundStyle(PanelSurface.primary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            UIPasteboardLikeSend(peer: peer)
                        } label: {
                            Image(systemName: copiedTick ? "checkmark" : "paperplane.fill")
                                .font(.system(size: 10))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(PanelSurface.accent)
                        .help(L("nearby.send", "Send clipboard text"))
                    }
                    .padding(.vertical, 2)
                }
            }

            if let error = service.lastError {
                Text(error)
                    .font(.system(size: 9))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.cardBorder, lineWidth: 1)
        )
    }

    /// Sends the current general pasteboard string to the peer.
    private func UIPasteboardLikeSend(peer: NearbyShareService.Peer) {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        service.sendText(text, to: peer.id)
        copiedTick = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copiedTick = false }
    }
}
