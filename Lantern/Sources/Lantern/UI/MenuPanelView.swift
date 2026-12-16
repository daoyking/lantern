// MenuPanelView.swift — Main SwiftUI panel view

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MenuPanelView: View {
    @StateObject private var runtime = FeatureRuntime.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var updateChecker = UpdateChecker.shared
    @State private var selectedTab: FeatureGroup = .windowsDock
    @State private var showSettings = false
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
        .frame(width: 380, height: 460)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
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
                showSettings = true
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
        HStack(spacing: 0) {
            ForEach(FeatureGroup.allCases, id: \.self) { group in
                TabButton(
                    isSelected: selectedTab == group,
                    icon: group.icon,
                    label: group.shortLabel
                ) {
                    selectedTab = group
                }
            }
        }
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
                        if group == .tools, runtime.activeFeatures.contains(.appLock) {
                            AppLockSection(service: AppLockService.shared)
                        }
                        if group == .tools, runtime.activeFeatures.contains(.bluetoothUnlock) {
                            BluetoothUnlockSection(service: BluetoothUnlockService.shared)
                        }
                        if group == .tools, runtime.activeFeatures.contains(.hud) {
                            HUDSection(service: HUDService.shared)
                        }
                        if group == .tools, runtime.activeFeatures.contains(.keyboardShortcuts) {
                            ShortcutsSection(service: HotkeyService.shared)
                        }
                        if group == .tools, runtime.activeFeatures.contains(.archives) {
                            ArchivesSection(service: ArchiveService.shared)
                        }
                        if group == .tools, runtime.activeFeatures.contains(.emoji) {
                            EmojiSection(service: EmojiService.shared)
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
            Text(String(format: L("ui.version", "Lantern v%@"), MenuPanelView.appVersion))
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
            .help(L("ui.quit", "Quit Lantern"))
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
}

// MARK: - Supporting Views

struct TabButton: View {
    let isSelected: Bool
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                Text(label)
                    .font(.system(size: 9, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isSelected ? Color.white : PanelSurface.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 2)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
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
                        .font(.subheadline.weight(.medium))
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
                    .font(.caption)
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
                Toggle(isOn: Binding(
                    get: { runtime.activeFeatures.contains(feature) },
                    set: { _ in runtime.toggle(feature) }
                )) {
                    EmptyView()
                }
                .toggleStyle(.switch)
                .labelsHidden()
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

// MARK: - Panel Styling

enum PanelSurface {
    // Sapphire-style translucent surfaces: cards float as white-on-glass
    // chips over the panel's ultraThinMaterial backdrop instead of opaque
    // near-black blocks.
    // Sapphire 3.7 measured shell: translucent blue-on-blue glass. These
    // tokens are shared by the legacy feature rows so embedded sections keep
    // the same palette inside the new SapphireSettingsView.
    static var background: Color { Color.white.opacity(0.06) }
    static var headerBackground: Color { Color.white.opacity(0.05) }
    static var tabBarBackground: Color { Color.white.opacity(0.04) }
    static var footerBackground: Color { Color.white.opacity(0.04) }
    static var cardBackground: Color { Color.white.opacity(0.065) }
    static var selectedTabBackground: Color { Color.blue.opacity(0.85) }
    static var primary: Color { .white }
    static var secondary: Color { .white.opacity(0.62) }
    static var tertiary: Color { .white.opacity(0.42) }
    static var accent: Color { .blue }
    static var border: Color { .white.opacity(0.12) }
    static var cardBorder: Color { .white.opacity(0.10) }
    static var separator: Color { .white.opacity(0.10) }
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


// MARK: - App Lock (Sapphire appLock subset)

/// Choose apps that require Touch ID / login password before opening.
struct AppLockSection: View {
    @ObservedObject var service: AppLockService
    @State private var showAppPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.app.dashed")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("applock.section.title", "App Lock"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                HStack(spacing: 4) {
                    Circle()
                        .fill(service.isArmed ? Color.green : PanelSurface.tertiary)
                        .frame(width: 6, height: 6)
                    Text(service.isArmed
                         ? L("applock.section.armed", "Armed")
                         : L("applock.section.off", "Off"))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.tertiary)
                }
            }

            if service.protectedApps.isEmpty {
                Text(L("applock.section.empty", "No protected apps yet. Add one below."))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.tertiary)
            } else {
                ForEach(service.protectedApps, id: \.self) { bundleID in
                    HStack(spacing: 6) {
                        Image(systemName: "app.dashed")
                            .font(.system(size: 10))
                            .foregroundStyle(PanelSurface.accent)
                        Text(service.appName(for: bundleID))
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button {
                            service.removeApp(bundleID)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(PanelSurface.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help(L("applock.section.remove", "Remove"))
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.allowsMultipleSelection = true
                    panel.allowedContentTypes = [.application]
                    panel.message = L("applock.picker.message", "Choose apps to protect")
                    panel.begin { response in
                        guard response == .OK else { return }
                        for url in panel.urls {
                            if let bundle = Bundle(url: url), let id = bundle.bundleIdentifier {
                                service.addApp(id)
                            }
                        }
                    }
                } label: {
                    Label(L("applock.section.add", "Add App"),
                          systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background(PanelSurface.selectedTabBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    service.lockNow()
                } label: {
                    Text(L("applock.section.lockNow", "Lock Now"))
                        .font(.system(size: 11, weight: .medium))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background(PanelSurface.selectedTabBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!service.isArmed)
            }

            Toggle(L("applock.section.relockSwitch", "Re-lock when switching away"),
                   isOn: Binding(get: { service.relockOnSwitch },
                                 set: { service.relockOnSwitch = $0; service.applySettings() }))
                .font(.system(size: 10))
                .toggleStyle(.switch)
                .controlSize(.mini)
            Toggle(L("applock.section.relockSleep", "Re-lock after sleep / screensaver"),
                   isOn: Binding(get: { service.relockOnSleep },
                                 set: { service.relockOnSleep = $0; service.applySettings() }))
                .font(.system(size: 10))
                .toggleStyle(.switch)
                .controlSize(.mini)
            HStack(spacing: 6) {
                Text(L("applock.section.idle", "Idle re-lock (min)"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Stepper(value: Binding(get: { service.idleMinutes },
                                       set: { service.idleMinutes = $0; service.applySettings() }),
                        in: 0...240) {
                    Text(service.idleMinutes == 0
                         ? L("applock.section.never", "Never")
                         : String(service.idleMinutes))
                        .font(.system(size: 10, design: .monospaced))
                }
                .controlSize(.mini)
            }
            if let status = service.statusText {
                Text(status)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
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

// MARK: - Bluetooth Unlock (Sapphire bluetoothUnlock subset)

/// Trusted Bluetooth device acts as a proximity key for the panel lock.
struct BluetoothUnlockSection: View {
    @ObservedObject var service: BluetoothUnlockService

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "lock.iphone")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("btunlock.section.title", "Bluetooth Unlock"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                HStack(spacing: 4) {
                    Circle()
                        .fill(service.isNear ? Color.green : PanelSurface.tertiary)
                        .frame(width: 6, height: 6)
                    Text(service.isNear
                         ? L("btunlock.section.near", "Near")
                         : L("btunlock.section.away", "Away"))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.tertiary)
                }
            }

            Text(L("btunlock.section.hint", "Unlocks the Lantern panel, not the macOS login screen."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            if let name = service.trustedDeviceName {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                    Text(name)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if let rssi = service.lastRSSI {
                        Text("\(rssi) dBm")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(rssi >= service.rssiThreshold
                                             ? Color.green : PanelSurface.tertiary)
                    }
                    Button {
                        service.forgetDevice()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(PanelSurface.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help(L("btunlock.section.forget", "Forget device"))
                }
            } else {
                Text(L("btunlock.section.choose", "Pick a nearby device to trust:"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
                if service.knownDevices.isEmpty {
                    Text(L("btunlock.section.scanning", "Scanning… enable Bluetooth Radar to see devices."))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.tertiary)
                } else {
                    ForEach(service.knownDevices) { entry in
                        Button {
                            service.trust(entry)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .font(.system(size: 10))
                                    .foregroundStyle(PanelSurface.accent)
                                Text(entry.name)
                                    .font(.system(size: 11))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Text("\(entry.rssi) dBm")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(PanelSurface.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 6) {
                Text(L("btunlock.section.threshold", "Near threshold (dBm)"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Stepper(value: Binding(get: { service.rssiThreshold },
                                       set: { service.rssiThreshold = $0 }),
                        in: -90...(-30), step: 5) {
                    Text("\(service.rssiThreshold)")
                        .font(.system(size: 10, design: .monospaced))
                }
                .controlSize(.mini)
            }
            Toggle(L("btunlock.section.unlockNear", "Unlock panel when near"),
                   isOn: Binding(get: { service.unlockOnNear },
                                 set: { service.unlockOnNear = $0 }))
                .font(.system(size: 10))
                .toggleStyle(.switch)
                .controlSize(.mini)
            Toggle(L("btunlock.section.lockFar", "Re-lock when device leaves"),
                   isOn: Binding(get: { service.lockOnFar },
                                 set: { service.lockOnFar = $0 }))
                .font(.system(size: 10))
                .toggleStyle(.switch)
                .controlSize(.mini)
            if let status = service.statusText {
                Text(status)
                    .font(.system(size: 10))
                    .foregroundStyle(service.isNear ? Color.green : PanelSurface.tertiary)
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


// MARK: - Custom HUD (Sapphire hud subset)

/// Settings for the custom volume HUD that appears when using volume keys.
struct HUDSection: View {
    @ObservedObject var service: HUDService

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "dial.medium.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("hud.section.title", "Custom HUD"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(service.lastTrigger)
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.tertiary)
                    .lineLimit(1)
            }

            Text(L("hud.section.hint", "Shows a custom volume indicator when you press the volume keys. System HUD stays on."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            HStack(spacing: 6) {
                Text(L("hud.section.style", "Style"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Picker("", selection: Binding(
                    get: { service.style },
                    set: { service.style = $0 }
                )) {
                    Text(L("hud.style.bar", "Bar")).tag(HUDService.Style.bar)
                    Text(L("hud.style.dots", "Dots")).tag(HUDService.Style.dots)
                    Text(L("hud.style.thin", "Thin")).tag(HUDService.Style.thin)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                .controlSize(.mini)
            }

            HStack(spacing: 6) {
                Text(L("hud.section.duration", "Duration (s)"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Stepper(value: Binding(
                    get: { service.duration },
                    set: { service.duration = $0 }
                ), in: 1...6, step: 0.5) {
                    Text(String(format: "%.1f", service.duration))
                        .font(.system(size: 10, design: .monospaced))
                }
                .controlSize(.mini)
            }

            Toggle(L("hud.section.accent", "Use accent color"),
                   isOn: Binding(get: { service.useAccentColor },
                                 set: { service.useAccentColor = $0 }))
                .font(.system(size: 10))
                .toggleStyle(.switch)
                .controlSize(.mini)

            Button {
                service.preview()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "eye")
                        .font(.system(size: 10))
                    Text(L("hud.section.preview", "Preview HUD"))
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .background(PanelSurface.selectedTabBackground)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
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


// MARK: - Keyboard Shortcuts (Sapphire keyboardShortcuts subset)

/// Captures a key combination: Esc cancels, Delete clears, any other key
/// commits with its modifier flags. Uses a local event monitor so it only
/// listens while the user is recording in this panel.
struct HotkeyRecorder: View {
    let onCapture: (UInt32, UInt32) -> Void
    let onClear: () -> Void
    let onCancel: () -> Void

    @State private var monitor: Any?

    var body: some View {
        Text(L("hotkey.record.hint", "Press a combo…"))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white)
            .padding(.vertical, 5)
            .padding(.horizontal, 10)
            .background(Color.accentColor.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onAppear {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    if event.keyCode == 53 {           // Esc
                        DispatchQueue.main.async { onCancel() }
                        return nil
                    }
                    if event.keyCode == 51 {           // Delete/Backspace
                        DispatchQueue.main.async { onClear() }
                        return nil
                    }
                    // Require at least one modifier to avoid binding a bare key.
                    let mods = HotkeyCombo.carbonModifiers(event.modifierFlags)
                    if mods != 0 {
                        let keyCode = UInt32(event.keyCode)
                        DispatchQueue.main.async { onCapture(keyCode, mods) }
                    }
                    return nil   // swallow while recording
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}

/// Central list of every global hotkey, with record / clear and conflict hints.
struct ShortcutsSection: View {
    @ObservedObject var service: HotkeyService
    @State private var recording: AppFeature?
    @State private var conflictMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "command")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("hotkey.section.title", "Keyboard Shortcuts"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let last = service.lastTriggered {
                    Text(last)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.green)
                        .lineLimit(1)
                }
            }

            Text(L("hotkey.section.hint", "Global hotkeys work anywhere on your Mac. Record a combo, or Delete to clear."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            ForEach(HotkeyService.bindableActions) { action in
                HStack(spacing: 8) {
                    Text(L(action.labelKey, action.labelFallback))
                        .font(.system(size: 11))
                        .foregroundStyle(PanelSurface.primary)
                        .lineLimit(1)
                    Spacer()
                    if recording == action.feature {
                        HotkeyRecorder(
                            onCapture: { keyCode, mods in
                                let conflicts = service.conflicts(for: keyCode, modifiers: mods, excluding: action.feature)
                                if let first = conflicts.first {
                                    conflictMessage = L("hotkey.conflict.prefix", "Already used by:")
                                        + " " + L(first.labelKey, first.labelFallback)
                                } else {
                                    service.setBinding(action, keyCode: keyCode, modifiers: mods)
                                    conflictMessage = nil
                                }
                                recording = nil
                            },
                            onClear: {
                                service.clearBinding(action)
                                recording = nil
                            },
                            onCancel: { recording = nil }
                        )
                    } else if let combo = service.binding(for: action.feature) {
                        Button {
                            recording = action.feature
                            conflictMessage = nil
                        } label: {
                            Text(HotkeyCombo.display(keyCode: combo.keyCode, modifiers: combo.modifiers))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.vertical, 4)
                                .padding(.horizontal, 8)
                                .background(PanelSurface.selectedTabBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            recording = action.feature
                            conflictMessage = nil
                        } label: {
                            Text(L("hotkey.record", "Record…"))
                                .font(.system(size: 10))
                                .foregroundStyle(PanelSurface.tertiary)
                                .padding(.vertical, 4)
                                .padding(.horizontal, 8)
                                .background(PanelSurface.cardBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }

            if let msg = conflictMessage {
                Text(msg)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            }

            Text(L("hotkey.section.scope", "Shortcuts trigger Lantern actions only; system shortcuts are untouched."))
                .font(.system(size: 9))
                .foregroundStyle(PanelSurface.tertiary)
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


// MARK: - Archives (Sapphire archives subset)

/// Local archive extraction with a REAL progress bar driven by ditto/unzip/tar.
struct ArchivesSection: View {
    @ObservedObject var service: ArchiveService
    @State private var password = ""

    private var isBusy: Bool {
        service.phase == .listing || service.phase == .extracting
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "archivebox")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("archive.section.title", "Archives"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                phaseBadge()
            }

            Text(L("archive.section.hint", "Extract ZIP / tar locally with real progress. No upload, no backend."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            HStack(spacing: 6) {
                Button {
                    chooseArchive()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 10))
                        Text(L("archive.section.pick", "Choose Archive…"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(PanelSurface.selectedTabBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isBusy)

                if isBusy {
                    Button {
                        service.cancel()
                    } label: {
                        Text(L("archive.section.cancel", "Cancel"))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.vertical, 5)
                            .padding(.horizontal, 10)
                            .background(PanelSurface.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else if service.phase == .done {
                    Button {
                        service.revealDestination()
                    } label: {
                        Text(L("archive.section.reveal", "Show in Finder"))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.vertical, 5)
                            .padding(.horizontal, 10)
                            .background(PanelSurface.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            if !service.archiveName.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.zipper")
                            .font(.system(size: 10))
                            .foregroundStyle(PanelSurface.secondary)
                        Text(service.archiveName)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        if service.total > 0 {
                            Text("\(service.processed)/\(service.total)")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(PanelSurface.tertiary)
                        }
                    }

                    if service.total > 0 {
                        ProgressView(value: Double(service.processed), total: Double(service.total))
                            .progressViewStyle(.linear)
                            .controlSize(.small)
                        HStack {
                            Text(String(format: "%.0f%%", (service.progress ?? 0) * 100))
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(PanelSurface.secondary)
                            Spacer()
                            Text(L("archive.section.of", "of") + " \(service.total) " + L("archive.section.entries", "entries"))
                                .font(.system(size: 9))
                                .foregroundStyle(PanelSurface.tertiary)
                        }
                    } else if isBusy {
                        ProgressView()
                            .controlSize(.small)
                    }

                    if !service.statusText.isEmpty {
                        Text(service.statusText)
                            .font(.system(size: 10))
                            .foregroundStyle(service.phase == .failed ? Color.orange : PanelSurface.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(8)
                .background(PanelSurface.cardBackground.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if service.needsPassword {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("archive.password.hint", "Password protected — enter password to extract:"))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.secondary)
                    HStack(spacing: 6) {
                        SecureField(L("archive.password.field", "Password"), text: $password)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11))
                        Button {
                            let url = URL(fileURLWithPath: service.archivePath)
                            let pwd = password
                            password = ""
                            service.extract(url, password: pwd)
                        } label: {
                            Text(L("archive.password.extract", "Extract"))
                                .font(.system(size: 11, weight: .medium))
                                .padding(.vertical, 4)
                                .padding(.horizontal, 10)
                                .background(PanelSurface.selectedTabBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(password.isEmpty)
                    }
                }
            }

            HStack(spacing: 6) {
                Text(L("archive.section.destination", "Extract to"))
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
                Spacer()
                Picker("", selection: Binding(
                    get: { service.destinationMode },
                    set: { service.destinationMode = $0 }
                )) {
                    Text(L("archive.dest.downloads", "Downloads")).tag("downloads")
                    Text(L("archive.dest.alongside", "Beside archive")).tag("alongside")
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
                .controlSize(.mini)
            }

            Toggle(L("archive.section.trash", "Move archive to Trash when done"),
                   isOn: Binding(get: { service.moveToTrashWhenDone },
                                 set: { service.moveToTrashWhenDone = $0 }))
                .font(.system(size: 10))
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(10)
        .background(PanelSurface.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PanelSurface.cardBorder, lineWidth: 1)
        )
    }

    private func phaseBadge() -> some View {
        let text: String
        let color: Color
        switch service.phase {
        case .idle:
            text = L("archive.phase.idle", "Ready"); color = PanelSurface.tertiary
        case .listing:
            text = L("archive.phase.listing", "Counting…"); color = PanelSurface.secondary
        case .extracting:
            text = L("archive.phase.extracting", "Extracting…"); color = PanelSurface.accent
        case .done:
            text = L("archive.phase.done", "Done"); color = .green
        case .failed:
            text = L("archive.phase.failed", "Failed"); color = .orange
        case .cancelled:
            text = L("archive.phase.cancelled", "Cancelled"); color = PanelSurface.secondary
        }
        return Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
    }

    private func chooseArchive() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = ArchiveService.archiveExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.title = L("archive.panel.title", "Choose an archive to extract")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            DispatchQueue.main.async {
                self.password = ""
                service.extract(url)
            }
        }
    }
}


// MARK: - Emoji Picker (Sapphire emoji subset)

/// Entry point for the floating emoji picker. Shows permission state and a
/// manual shortcode field; the real picker is a separate interactive panel.
struct EmojiSection: View {
    @ObservedObject var service: EmojiService
    @State private var manualCode = ""

    private var hasAccess: Bool { AXIsProcessTrusted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "face.smiling")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("emoji.section.title", "Emoji Picker"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                HStack(spacing: 4) {
                    Circle()
                        .fill(hasAccess ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(hasAccess
                         ? L("emoji.section.ready", "Ready")
                         : L("emoji.section.copyMode", "Clipboard mode"))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.tertiary)
                }
            }

            Text(L("emoji.section.hint", "Search and type emoji into the app you were using — clipboard untouched."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            Button {
                service.openPanel()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 11))
                    Text(L("emoji.section.open", "Open Emoji Picker"))
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 10))
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(PanelSurface.selectedTabBackground)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            if !hasAccess {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                    Text(L("emoji.section.accessHint", "Grant Accessibility to type directly; otherwise emoji are copied."))
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                }
            }

            HStack(spacing: 6) {
                TextField(L("emoji.section.codePlaceholder", ":shortcode: or text"), text: $manualCode)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 10))
                Button {
                    let text = manualCode.trimmingCharacters(in: .whitespaces)
                    guard !text.isEmpty else { return }
                    // Resolve :shortcode: to a glyph if it matches a known emoji.
                    let code = text.replacingOccurrences(of: ":", with: "")
                    let emoji = EmojiService.allEmoji.first { $0.shortcode == code }
                    service.typeText(emoji.map { service.glyph(for: $0) } ?? text)
                    manualCode = ""
                } label: {
                    Text(L("emoji.section.type", "Type"))
                        .font(.system(size: 10, weight: .medium))
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(PanelSurface.selectedTabBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(manualCode.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if !service.statusText.isEmpty {
                Text(service.statusText)
                    .font(.system(size: 10))
                    .foregroundStyle(hasAccess ? Color.green : PanelSurface.secondary)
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


// MARK: - Nearby Share (Lantern↔Lantern text over LAN)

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
                Text(L("nearby.hint.empty", "Looking for other Lanterns on this network…"))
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

// MARK: - Storage section

struct StorageSection: View {
    @ObservedObject var service: StorageService

    private var isBusy: Bool { service.phase == .scanning }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("storage.section.title", "Disk Usage"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelSurface.title)
                Spacer()
                phaseBadge()
            }

            Text(L("storage.section.hint", "Scans your own folders with FileManager. Nothing is uploaded."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            HStack(spacing: 6) {
                Button {
                    service.scan()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10))
                        Text(isBusy ? L("storage.section.scanning", "Scanning…") : L("storage.section.scan", "Scan Now"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(PanelSurface.selectedTabBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isBusy)

                if isBusy {
                    Button {
                        service.cancel()
                    } label: {
                        Text(L("storage.section.cancel", "Cancel"))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.vertical, 5)
                            .padding(.horizontal, 10)
                            .background(PanelSurface.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let progress = service.progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(PanelSurface.cardBackground)
                        Capsule().fill(PanelSurface.accent)
                            .frame(width: geo.size.width * CGFloat(progress))
                    }
                }
                .frame(height: 5)
            }

            if !service.statusText.isEmpty {
                Text(service.statusText)
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
            }

            if !service.folders.isEmpty {
                Divider().background(PanelSurface.separator)
                Text(L("storage.section.folders", "Folders by size"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.secondary)
                ForEach(service.folders) { item in
                    StorageRow(item: item, showPath: true)
                }
            }

            if !service.largestFiles.isEmpty {
                Divider().background(PanelSurface.separator)
                Text(L("storage.section.largest", "Largest files"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.secondary)
                ForEach(service.largestFiles) { item in
                    StorageRow(item: item, showPath: false)
                }
            }
        }
    }

    @ViewBuilder
    private func phaseBadge() -> some View {
        let (text, color): (String, Color) = {
            switch service.phase {
            case .idle: return ("—", PanelSurface.tertiary)
            case .scanning: return (L("storage.phase.scanning", "Scanning"), .blue)
            case .done: return (L("storage.phase.done", "Done"), .green)
            case .cancelled: return (L("storage.phase.cancelled", "Cancelled"), .orange)
            case .failed: return (L("storage.phase.failed", "Failed"), .red)
            }
        }()
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }
}

private struct StorageRow: View {
    let item: StorageService.Item
    let showPath: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                .font(.system(size: 11))
                .foregroundStyle(item.isDirectory ? .cyan : PanelSurface.tertiary)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelSurface.title)
                    .lineLimit(1)
                if showPath {
                    Text(item.path)
                        .font(.system(size: 9))
                        .foregroundStyle(PanelSurface.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Text(item.formattedSize)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(PanelSurface.secondary)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
        }
        .help(item.path)
    }
}

// MARK: - Media Optimizer section

struct MediaOptimizerSection: View {
    @ObservedObject var service: MediaOptimizerService
    @State private var selectedURL: URL?
    @State private var showPicker = false

    private var isBusy: Bool { service.phase == .working }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelSurface.accent)
                Text(L("media.section.title", "Media Optimizer"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelSurface.title)
                Spacer()
                phaseBadge()
            }

            Text(L("media.section.hint", "Shrink images, transcode video/audio, extract text with OCR. Everything stays on this Mac."))
                .font(.system(size: 10))
                .foregroundStyle(PanelSurface.tertiary)

            // File picker
            HStack(spacing: 8) {
                Button {
                    showPicker = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 10))
                        Text(selectedURL?.lastPathComponent ?? L("media.section.choose", "Choose File"))
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(PanelSurface.selectedTabBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                if let url = selectedURL {
                    Text("\(service.kind(of: url).label) · \(formatBytes(service.fileSize(url)))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PanelSurface.tertiary)
                }
                Spacer()
            }
            .sheet(isPresented: $showPicker) {
                MediaFilePicker { url in selectedURL = url }
            }

            // Settings
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(L("media.section.maxEdge", "Max edge"))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.secondary)
                    Spacer()
                    Stepper(value: $service.maxDimension, in: 512...4096, step: 256) {
                        Text("\(service.maxDimension) px")
                            .font(.system(size: 10, design: .monospaced))
                    }
                    .controlSize(.mini)
                }
                HStack(spacing: 6) {
                    Text(L("media.section.quality", "JPEG quality"))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelSurface.secondary)
                    Spacer()
                    Slider(value: $service.jpegQuality, in: 0.3...1.0)
                        .frame(width: 110)
                    Text("\(Int(service.jpegQuality * 100))%")
                        .font(.system(size: 10, design: .monospaced))
                }
                Toggle(L("media.section.markdown", "OCR as Markdown list"), isOn: $service.ocrAsMarkdown)
                    .font(.system(size: 10))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }

            // Run
            HStack(spacing: 6) {
                Button {
                    if let url = selectedURL { service.optimize(url: url) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.rays")
                            .font(.system(size: 10))
                        Text(L("media.section.run", "Optimize"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(PanelSurface.selectedTabBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(selectedURL == nil || isBusy)
            }

            if isBusy {
                ProgressView(value: service.progress)
                    .progressViewStyle(.linear)
                    .controlSize(.small)
            }

            if !service.statusText.isEmpty {
                Text(service.statusText)
                    .font(.system(size: 10))
                    .foregroundStyle(PanelSurface.secondary)
            }

            // Result
            if let result = service.lastResult {
                Divider().background(PanelSurface.separator)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: result.kind.symbol)
                            .font(.system(size: 10))
                            .foregroundStyle(PanelSurface.accent)
                        Text(result.inputName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PanelSurface.title)
                            .lineLimit(1)
                        Spacer()
                        if let saved = result.savedPercent {
                            Text("-\(saved)%")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.green)
                        }
                    }
                    Text("\(formatBytes(result.inputSize)) → \(result.outputName == nil ? "—" : formatBytes(result.outputSize))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PanelSurface.secondary)
                    Text(result.note)
                        .font(.system(size: 9))
                        .foregroundStyle(PanelSurface.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    if result.outputName != nil {
                        Button {
                            service.revealLastOutput()
                        } label: {
                            Label(L("media.section.reveal", "Show in Downloads"), systemImage: "folder")
                                .font(.system(size: 10))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(PanelSurface.accent)
                    }
                }
            }

            // OCR
            if !service.ocrText.isEmpty {
                Divider().background(PanelSurface.separator)
                HStack {
                    Text(L("media.section.ocr", "Recognized Text"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PanelSurface.secondary)
                    Spacer()
                    Button {
                        service.copyOCRToPasteboard()
                    } label: {
                        Label(L("media.section.copy", "Copy"), systemImage: "doc.on.doc")
                            .font(.system(size: 10))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(PanelSurface.accent)
                }
                ScrollView {
                    Text(service.ocrText)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PanelSurface.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 120)
                .padding(8)
                .background(PanelSurface.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // History
            if !service.history.isEmpty {
                Divider().background(PanelSurface.separator)
                Text(L("media.section.history", "Recent"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelSurface.secondary)
                ForEach(service.history.prefix(5)) { item in
                    HStack(spacing: 6) {
                        Image(systemName: item.kind.symbol)
                            .font(.system(size: 9))
                            .foregroundStyle(PanelSurface.tertiary)
                        Text(item.inputName)
                            .font(.system(size: 10))
                            .foregroundStyle(PanelSurface.secondary)
                            .lineLimit(1)
                        Spacer()
                        if let saved = item.savedPercent {
                            Text("-\(saved)%")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func phaseBadge() -> some View {
        let (text, color): (String, Color) = {
            switch service.phase {
            case .idle: return (L("media.phase.idle", "Ready"), PanelSurface.tertiary)
            case .working: return (L("media.phase.working", "Working"), .blue)
            case .done: return (L("media.phase.done", "Done"), .green)
            case .failed: return (L("media.phase.failed", "Failed"), .red)
            }
        }()
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func formatBytes(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var v = Double(bytes); var i = 0
        while v >= 1024 && i < units.count - 1 { v /= 1024; i += 1 }
        return i == 0 ? "\(bytes) B" : String(format: "%.1f %@", v, units[i])
    }
}

private struct MediaFilePicker: View {
    let onPick: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            Text(L("media.picker.title", "Choose an image, video or audio file"))
                .font(.system(size: 13, weight: .semibold))
            MediaPickerNSView(onPick: { url in
                onPick(url)
                dismiss()
            })
            .frame(width: 560, height: 360)
            HStack {
                Spacer()
                Button(L("media.picker.cancel", "Cancel")) { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(width: 600, height: 440)
    }
}

private struct MediaPickerNSView: NSViewRepresentable {
    let onPick: (URL) -> Void

    func makeNSView(context: Context) -> NSView {
        let button = NSButton(title: L("media.picker.browse", "Browse…"), target: context.coordinator, action: #selector(Coordinator.browse))
        button.bezelStyle = .rounded
        button.frame = NSRect(x: 0, y: 0, width: 560, height: 28)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: 360))
        host.addSubview(button)
        return host
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        @objc func browse() {
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.message = L("media.picker.message", "Choose a media file to optimize")
            panel.begin { response in
                guard response == .OK, let url = panel.url else { return }
                self.onPick(url)
            }
        }
    }
}
