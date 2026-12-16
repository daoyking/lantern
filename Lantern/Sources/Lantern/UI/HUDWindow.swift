// HUDWindow.swift — borderless, non-activating panel that hosts the volume HUD.
//
// Distinct from NotchWindow: that one is pinned over the physical notch and
// hosts the whole dynamic island; this one is a small toast near the top
// center of the main display, ignores all mouse input, and only appears while
// HUDService.isVisible is true. It never takes focus or interrupts the user.

import AppKit
import Combine
import SwiftUI

/// Manages the single HUD overlay panel and its SwiftUI host.
public final class HUDWindowController {

    public static let shared = HUDWindowController()

    private var panel: NSPanel?
    private var hosting: NSHostingView<HUDView>?
    private var cancellable: AnyCancellable?
    private let service = HUDService.shared

    private init() {}

    public func start() {
        guard panel == nil else { return }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 76),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true   // HUD is display-only; never steals clicks

        let host = NSHostingView(rootView: HUDView(service: service))
        host.frame = panel.contentLayoutRect
        panel.contentView = host

        self.panel = panel
        self.hosting = host

        cancellable = service.$isVisible
            .receive(on: DispatchQueue.main)
            .sink { [weak self] visible in
                guard let self else { return }
                if visible { self.positionAndShow() } else { panel.orderOut(nil) }
            }
    }

    public func stop() {
        cancellable?.cancel(); cancellable = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        hosting = nil
    }

    private func positionAndShow() {
        guard let panel else { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = screenFrame.midX - panel.frame.width / 2
        // Sit just below the menu bar / notch area, like macOS's own HUD.
        let y = screenFrame.maxY - panel.frame.height - 36
        panel.setFrame(NSRect(x: x, y: y, width: panel.frame.width, height: panel.frame.height), display: false)
        panel.orderFrontRegardless()
    }
}

/// The HUD's SwiftUI content: a compact glass card with icon, label and a
/// level indicator whose shape follows the configured style.
struct HUDView: View {
    @ObservedObject var service: HUDService

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: service.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                Text(service.isMuted
                     ? L("hud.muted", "Muted")
                     : "\(Int(service.level * 100))%")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                Spacer()
                Text(service.kind == .volume
                     ? L("hud.label.volume", "Volume")
                     : L("hud.label.brightness", "Brightness"))
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            levelIndicator
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
        )
    }

    private var tint: Color {
        if !service.useAccentColor { return .white }
        return service.isMuted ? .orange : .accentColor
    }

    @ViewBuilder
    private var levelIndicator: some View {
        let fraction = service.isMuted ? 0 : service.level
        switch service.style {
        case .bar:
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule().fill(tint).frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 6)
        case .dots:
            let count = 12
            let filled = Int((fraction * CGFloat(count)).rounded())
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i < filled ? tint : Color.white.opacity(0.18))
                        .frame(height: 6)
                }
            }
        case .thin:
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.14))
                    Rectangle().fill(tint).frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 2)
        }
    }
}
