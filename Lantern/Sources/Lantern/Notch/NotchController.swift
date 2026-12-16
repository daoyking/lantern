// NotchController.swift — ties the notch layer together.
//
// Owns the window, morph engine, state machine and hover monitor; decides
// when state changes; renders the stage. This is the small, honest core of
// Sapphire's 3,700-line NotchController — enough to run a real hardware-notch
// panel with hover/click expansion. Feature content is injected as a closure
// by the owner (N4 wires the existing DynamicIsland face into it).

import AppKit
import CoreGraphics
import SwiftUI

@MainActor
public final class NotchController: ObservableObject {

    // MARK: - Published state (for any SwiftUI observer)

    @Published public private(set) var state: NotchState = .initial
    @Published public private(set) var geometry: NotchGeometry

    // MARK: - Core parts

    public let window: NotchWindow
    private let morphEngine: NotchMorphEngine
    private var resolver: NotchStateResolver
    private let hoverMonitor = NotchHoverMonitor()
    private var hostingView: NSHostingView<AnyView>?

    /// Supplies the expanded content. Set by the owner before `start()` or
    /// anytime afterwards; the stage re-renders on the next frame.
    public var contentBuilder: (() -> AnyView)? {
        didSet { render() }
    }

    /// Callback so the owner can react to state transitions (e.g. start/stop
    /// metrics polling when the notch expands).
    public var onStateChange: ((NotchState) -> Void)?

    private weak var screen: NSScreen?
    private var isRunning = false

    // MARK: - Init

    /// Persisted appearance settings. The settings page mutates the shared
    /// instance and calls `applyAppearance()` for live feedback.
    public let appearance: NotchAppearance

    public init(
        screen: NSScreen? = nil,
        profile: NotchSpringProfile? = nil,
        appearance: NotchAppearance = .shared
    ) {
        self.appearance = appearance
        let target = screen ?? NotchGeometry.targetScreen() ?? NSScreen.main
        let resolved: NSScreen? = target
        let measured = resolved.map { NotchGeometry.resolve(for: $0) }
            ?? NotchGeometry(cameraWidth: nil, bandHeight: 32, closedWidth: 185, scale: 2)
        let geo = appearance.geometryOverride(measured)
        self.geometry = geo
        self.screen = resolved

        let spring = profile ?? appearance.springProfile
        let initial = NotchStateResolver(geometry: geo, appearance: appearance).targets(for: .initial)
        self.morphEngine = NotchMorphEngine(initial: initial, profile: spring)
        self.resolver = NotchStateResolver(geometry: geo, appearance: appearance)

        let frame = NSRect(
            x: 0, y: 0,
            width: initial.width, height: initial.height
        )
        self.window = NotchWindow(
            contentRect: frame,
            displayID: resolved?.displayID ?? CGMainDisplayID(),
            screen: resolved
        )
        // Every frame: resize the window + rebuild the stage at the new size.
        morphEngine.onFrame = { [weak self] values in
            guard let self, let screen = self.screen else { return }
            let frame = self.resolver.frame(for: values, on: screen)
            self.window.setFrame(frame, display: false)
            self.render(values: values)
        }
    }

    // MARK: - Lifecycle

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        reposition()
        window.orderFrontRegardless()
        installHover()
    }

    public func stop() {
        isRunning = false
        hoverMonitor.stop()
        window.orderOut(nil)
    }

    /// Re-resolve geometry for the current screen (call on display change).
    public func refreshGeometry(screen: NSScreen? = nil) {
        let target = screen ?? self.screen ?? NotchGeometry.targetScreen()
        guard let target else { return }
        self.screen = target
        let measured = NotchGeometry.resolve(for: target)
        let geo = appearance.geometryOverride(measured)
        self.geometry = geo
        self.resolver = NotchStateResolver(geometry: geo, appearance: appearance)
        morphEngine.snap(to: resolver.targets(for: state))
        reposition()
        installHover()
    }

    /// Re-read persisted appearance settings and apply them live: rebuild the
    /// resolver (width/height/radii/scale), switch the spring profile, and
    /// morph to the new target for the current state. Called from Settings.
    public func applyAppearance() {
        let measured = screen.map { NotchGeometry.resolve(for: $0) }
            ?? NotchGeometry(cameraWidth: nil, bandHeight: 32, closedWidth: 185, scale: 2)
        let geo = appearance.geometryOverride(measured)
        self.geometry = geo
        self.resolver = NotchStateResolver(geometry: geo, appearance: appearance)
        morphEngine.setProfile(appearance.springProfile)
        morphEngine.morph(to: resolver.targets(for: state))
        reposition()
        installHover()
    }

    // MARK: - State transitions

    /// Pointer entered/left the notch zone. Only drives hover expansion;
    /// click expansion is "stronger" and is not collapsed by hover exit.
    public func setPointerNear(_ near: Bool) {
        let target: NotchState
        if near {
            target = state.rank >= NotchState.clickExpanded.rank ? state : .hoverExpanded
        } else {
            target = state == .clickExpanded ? .clickExpanded : .initial
        }
        transition(to: target)
    }

    /// Click toggles between collapsed and fully expanded.
    public func toggleExpanded() {
        transition(to: state == .clickExpanded ? .initial : .clickExpanded)
    }

    private func transition(to newState: NotchState) {
        guard newState != state else { return }
        state = newState
        onStateChange?(newState)
        morphEngine.morph(to: resolver.targets(for: newState))
    }

    // MARK: - Rendering

    private func reposition() {
        guard let screen else { return }
        let values = morphEngine.values
        let frame = resolver.frame(for: values, on: screen)
        window.pin(to: frame, on: screen)
        render(values: values)
    }

    /// Rebuild the hosted SwiftUI tree with current morph values/state.
    private func render(values: NotchMorphValues? = nil) {
        let v = values ?? morphEngine.values
        let content = contentBuilder?() ?? AnyView(EmptyView())
        let root = NotchStageView(
            values: v,
            state: state,
            isFloatingIsland: geometry.isFloatingIsland,
            content: { content }
        )
        let wrapped = AnyView(root.onTapGesture { [weak self] in
            self?.toggleExpanded()
        })
        if let hostingView {
            hostingView.rootView = wrapped
        } else {
            let hosting = NSHostingView(rootView: wrapped)
            hosting.frame = NSRect(
                origin: .zero,
                size: CGSize(width: v.width, height: v.height)
            )
            hosting.wantsLayer = true
            hosting.layer?.backgroundColor = NSColor.clear.cgColor
            window.contentView = hosting
            hostingView = hosting
        }
        hostingView?.frame = NSRect(
            origin: .zero,
            size: CGSize(width: v.width, height: v.height)
        )
    }

    // MARK: - Input

    private func installHover() {
        guard let screen else { return }
        let rect = resolver.frame(for: resolver.targets(for: .initial), on: screen)
        hoverMonitor.onHoverChanged = { [weak self] inside in
            self?.setPointerNear(inside)
        }
        hoverMonitor.start(screen: screen, notchRect: rect)
    }
}
