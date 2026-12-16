// NotchGeometry.swift — physical-notch measurement, distilled from Sapphire's
// NotchConfiguration + NotchDisplayMetrics.
//
// macOS exposes no public "notch size" API. The reliable public signal is the
// pair of auxiliary top areas AppKit reports for notched built-in displays:
//
//     notchWidth  = rightArea.minX - leftArea.maxX
//     notchHeight = screen.safeAreaInsets.top
//
// On external / notchless displays those areas are nil, so we degrade to a
// floating island: a centred pill sized from the menu-bar height. This is the
// single source of truth for "how big is the closed notch on this screen".

import AppKit
import CoreGraphics
import Foundation

// MARK: - Resolved geometry

/// Everything the notch window/shape needs to know about one display.
/// Value type so it can be cached, compared, and handed to SwiftUI freely.
public struct NotchGeometry: Equatable, Sendable {

    /// Physical width of the camera cut-out in points (nil on notchless displays).
    public let cameraWidth: CGFloat?
    /// Height of the closed notch / menu bar band in points.
    public let bandHeight: CGFloat
    /// Width of the closed notch in points. On notched displays this is the
    /// camera width + a small bleed; on notchless displays it is derived from
    /// the band height (classic 6.25:1 floating-island ratio).
    public let closedWidth: CGFloat
    /// Backing scale factor of the display, used to snap to whole pixels.
    public let scale: CGFloat

    public var hasHardwareNotch: Bool { cameraWidth != nil }
    public var isFloatingIsland: Bool { cameraWidth == nil }

    public var closedSize: CGSize { CGSize(width: closedWidth, height: bandHeight) }

    public init(
        cameraWidth: CGFloat?,
        bandHeight: CGFloat,
        closedWidth: CGFloat,
        scale: CGFloat
    ) {
        self.cameraWidth = cameraWidth
        self.bandHeight = bandHeight
        self.closedWidth = closedWidth
        self.scale = scale
    }

    // MARK: Rules (mirrored from Sapphire's measured constants)

    /// Gap between the full frame and the usable area, i.e. the menu bar band.
    public static let plausibleMenuBarGap: ClosedRange<CGFloat> = 16...64
    public static let menuBarSeparator: CGFloat = 1
    public static let fallbackMenuBarHeight: CGFloat = 24
    /// Extra width so the drawn capsule covers the true cut-out edge-to-edge.
    public static let hardwareNotchWidthPadding: CGFloat = 4
    /// Floating-island aspect ratio: bar height × 6.25 ≈ 150pt at 24pt tall.
    public static let notchlessWidthPerBarHeight: CGFloat = 6.25
    /// Below this the screen is treated as having no usable safe area.
    public static let minimumSafeAreaTop: CGFloat = 1

    // MARK: Measurement

    /// The camera cut-out width, derived from the two auxiliary top areas.
    /// Returns nil when either area is missing (external / notchless display).
    public static func cameraWidth(
        safeAreaTop: CGFloat,
        leftArea: CGRect?,
        rightArea: CGRect?
    ) -> CGFloat? {
        guard safeAreaTop >= minimumSafeAreaTop,
              let leftArea, let rightArea else { return nil }
        let width = rightArea.minX - leftArea.maxX
        return width.isFinite && width > 0 ? width : nil
    }

    public static func menuBarGap(frame: CGRect, visibleFrame: CGRect) -> CGFloat {
        frame.maxY - visibleFrame.maxY
    }

    /// Resolve geometry for a screen. Pure function — no mutable global state,
    /// so the caller decides caching policy.
    public static func resolve(for screen: NSScreen) -> NotchGeometry {
        let scale = screen.backingScaleFactor > 0 ? screen.backingScaleFactor : 2
        let safeTop = screen.safeAreaInsets.top
        let camera = cameraWidth(
            safeAreaTop: safeTop,
            leftArea: screen.auxiliaryTopLeftArea,
            rightArea: screen.auxiliaryTopRightArea
        )

        let rawBandHeight: CGFloat
        if camera != nil {
            rawBandHeight = safeTop
        } else {
            let gap = menuBarGap(frame: screen.frame, visibleFrame: screen.visibleFrame)
            if plausibleMenuBarGap.contains(gap) {
                rawBandHeight = gap - menuBarSeparator
            } else {
                let thickness = NSStatusBar.system.thickness
                rawBandHeight = max(
                    fallbackMenuBarHeight,
                    thickness.isFinite ? thickness : 0
                )
            }
        }

        let band = snapToPixel(rawBandHeight, scale: scale)
        let rawWidth = camera.map { $0 + hardwareNotchWidthPadding }
            ?? band * notchlessWidthPerBarHeight
        return NotchGeometry(
            cameraWidth: camera,
            bandHeight: band,
            closedWidth: snapToEvenPixels(rawWidth, scale: scale),
            scale: scale
        )
    }

    /// Convenience for "does this screen have a physical notch".
    public static func hasHardwareNotch(on screen: NSScreen?) -> Bool {
        guard let screen else { return false }
        return resolve(for: screen).hasHardwareNotch
    }

    /// The screen that should host the notch: built-in display first (that's
    /// where a hardware notch lives), falling back to the main display.
    public static func targetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        if let builtIn = screens.first(where: { CGDisplayIsBuiltin($0.displayID) != 0 }) {
            return builtIn
        }
        return NSScreen.main ?? screens.first
    }

    // MARK: Pixel snapping

    /// Round to the nearest whole backing pixel so the capsule edge is crisp.
    public static func snapToPixel(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        guard scale.isFinite, scale > 0 else { return value }
        return (value * scale).rounded() / scale
    }

    /// Round to an even number of backing pixels (keeps symmetric corners).
    public static func snapToEvenPixels(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        guard scale.isFinite, scale > 0 else { return value }
        let pixels = (value * scale).rounded()
        let even = pixels.truncatingRemainder(dividingBy: 2) == 0 ? pixels : pixels + 1
        return even / scale
    }
}

// MARK: - NSScreen display id helper

public extension NSScreen {
    /// CoreGraphics display id, used to track a notch window across screen
    /// configuration changes (display added/removed, resolution switch).
    var displayID: CGDirectDisplayID {
        // "NSScreen Number" is the documented key in deviceDescription;
        // kCGDeviceDisplayIDKey is not exported to Swift.
        let key = NSDeviceDescriptionKey(rawValue: "NSScreen Number")
        if let id = deviceDescription[key] as? NSNumber {
            return id.uint32Value
        }
        return CGMainDisplayID()
    }
}
