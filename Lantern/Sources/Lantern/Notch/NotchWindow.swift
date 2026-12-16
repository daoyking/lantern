// NotchWindow.swift — the real notch panel, distilled from Sapphire's
// DynamicFocusWindow (AppDelegate.swift:36).
//
// A borderless, non-activating NSPanel pinned over the physical notch. The
// window itself is an empty transparent stage: it owns no content and no
// telemetry. SwiftUI content is hosted by the controller (N3/N4). Keeping the
// window class independent means it can be unit-inspected and reused per
// display (Sapphire creates one per screen).
//
// Collection behaviour is what makes it behave like the notch rather than a
// normal window: visible on every Space, present in full-screen, stationary
// (excluded from Mission Control), and skipped by Cmd+Tab cycling.

import AppKit
import CoreGraphics
import Foundation

public final class NotchWindow: NSPanel {

    /// CoreGraphics id of the display this panel is pinned to. Tracked so a
    /// display-configuration change can re-resolve geometry without guessing.
    public private(set) var targetDisplayID: CGDirectDisplayID

    /// Optional hook fired by the controller when the panel's frame changes
    /// (e.g. morph resize), so geometry-dependent overlays can follow.
    public var onFrameChange: ((NSRect) -> Void)?
    public var onTeardown: (() -> Void)?

    /// Panel can receive mouse events (needed for hover expansion in N3) but
    /// never becomes the key window — the app underneath keeps focus.
    public init(
        contentRect: NSRect,
        displayID: CGDirectDisplayID,
        screen: NSScreen? = nil
    ) {
        self.targetDisplayID = displayID
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        isMovable = false
        isMovableByWindowBackground = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true

        level = .statusBar
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        // Tie the panel to one display so it does not drift to the main screen
        // when the screen configuration changes.
        if let screen {
            targetDisplayID = screen.displayID
        }
    }

    /// Re-pin the panel to a new frame on a specific screen. Top edge is
    /// pinned; width/height grow downward and around centre-x by the caller.
    public func pin(to frame: NSRect, on screen: NSScreen) {
        targetDisplayID = screen.displayID
        setFrame(frame, display: false)
        orderFrontRegardless()
    }

    public func teardown() {
        onFrameChange = nil
        orderOut(nil)
        close()
        onTeardown?()
        onTeardown = nil
    }

    // MARK: - Retain focus discipline

    /// A borderless panel can still steal focus if asked to become key. Refuse
    /// it so the notch never interrupts the app the user is working in.
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    /// Report the panel's display for geometry re-resolution.
    public var currentScreen: NSScreen? {
        NSScreen.screens.first { $0.displayID == targetDisplayID }
    }
}
