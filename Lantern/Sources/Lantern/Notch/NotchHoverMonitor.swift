// NotchHoverMonitor.swift — pointer-proximity detection for the notch,
// distilled from Sapphire's NotchHoverMonitor (the 39KB file does far more —
// drag envelopes, file drops, watchdogs — but the core signal is this).
//
// A global mouse-moved monitor samples the pointer and tests it against the
// notch band plus a proximity margin. When containment flips, it fires a
// callback so the controller can morph between .initial and .hoverExpanded.
// No probe window is needed for the basic case: a global monitor sees every
// pointer move, even over other apps, which is what "hover the notch" means.

import AppKit
import CoreGraphics
import Foundation

@MainActor
public final class NotchHoverMonitor {

    /// Callback fired when the pointer enters/leaves the hover zone.
    /// `inside` reflects containment of the zone (band + margin).
    public var onHoverChanged: ((_ inside: Bool) -> Void)?

    /// Distance outside the notch rectangle that still counts as "near".
    /// Sapphire uses 32pt; kept configurable so the feel can be tuned.
    public var proximityMargin: CGFloat

    private var monitor: Any?
    private var hoverRect: CGRect = .zero
    private var screenRect: CGRect = .zero
    private var lastInside = false
    private weak var screen: NSScreen?

    public init(proximityMargin: CGFloat = 32) {
        self.proximityMargin = proximityMargin
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    /// (Re)bind the monitor to a screen and the current closed-notch rect.
    /// Calling again updates geometry without reinstalling the event tap.
    public func start(screen: NSScreen, notchRect: CGRect) {
        self.screen = screen
        self.screenRect = screen.frame
        self.hoverRect = notchRect
        if monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) {
                [weak self] _ in self?.sample()
            }
        }
    }

    public func update(notchRect: CGRect, screen: NSScreen) {
        self.hoverRect = notchRect
        self.screen = screen
        self.screenRect = screen.frame
    }

    public func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        lastInside = false
    }

    // MARK: - Sampling

    private func sample() {
        let point = NSEvent.mouseLocation
        let expanded = hoverRect.insetBy(dx: -proximityMargin, dy: -proximityMargin)
        let inside = expanded.contains(point)
        guard inside != lastInside else { return }
        lastInside = inside
        onHoverChanged?(inside)
    }

    /// Whether a given screen point is currently inside the hover zone.
    /// Exposed for tests and for click hit-testing in the controller.
    public func contains(point: CGPoint) -> Bool {
        hoverRect.insetBy(dx: -proximityMargin, dy: -proximityMargin).contains(point)
    }
}
