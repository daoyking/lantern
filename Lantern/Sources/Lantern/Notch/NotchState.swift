// NotchState.swift — the notch state machine and target-size resolution,
// distilled from Sapphire's NotchController.NotchState + NotchConfiguration.
//
// Four states, ordered by how far the notch has opened:
//   .initial        closed pill flush with the hardware notch
//   .hoverExpanded  gentle 1.1× swell when the pointer approaches
//   .autoExpanded   opened by a live activity (music, timer, agent session)
//   .clickExpanded  fully opened by a click, content shown in the card
//
// The state machine is pure: it maps (state, geometry) → target morph values.
// Deciding *when* to change state belongs to the hover monitor (N3); rendering
// belongs to the morph engine (N2).

import AppKit
import CoreGraphics
import Foundation

public enum NotchState: Equatable, Sendable {
    case initial
    case hoverExpanded
    case autoExpanded
    case clickExpanded

    /// Click expansion is the "strongest" — other sources cannot collapse it.
    public var rank: Int {
        switch self {
        case .initial:        return 0
        case .hoverExpanded:  return 1
        case .autoExpanded:   return 2
        case .clickExpanded:  return 3
        }
    }
}

/// Resolves a state into concrete morph targets for a given geometry.
/// Kept as a value type so tests can assert exact sizes without a window.
public struct NotchStateResolver {

    public var geometry: NotchGeometry
    /// Width of the fully expanded card. Defaults to a Sapphire-like 340pt,
    /// floor'd at the closed width so small notches never shrink on expand.
    public var expandedWidth: CGFloat
    /// Extra height below the notch band when fully expanded.
    public var expandedExtraHeight: CGFloat
    /// Closed-notch swell factor when the pointer approaches (Sapphire scaleFactor).
    public var hoverScale: CGFloat
    /// Corner radius of the closed pill on hardware notches.
    public var closedCornerRadius: CGFloat
    /// Lower corner radius of the fully expanded card.
    public var expandedCornerRadius: CGFloat

    public init(
        geometry: NotchGeometry,
        // Sapphire's expanded stage spans ~1043pt (AX-measured x 273–1316)
        // with four widgets side by side — the old 340pt chip column could
        // never host that layout.
        expandedWidth: CGFloat = 1040,
        expandedExtraHeight: CGFloat = 105,
        hoverScale: CGFloat = 1.10,
        closedCornerRadius: CGFloat = 8,
        expandedCornerRadius: CGFloat = 24
    ) {
        self.geometry = geometry
        self.expandedWidth = max(expandedWidth, geometry.closedWidth)
        self.expandedExtraHeight = expandedExtraHeight
        self.hoverScale = hoverScale
        self.closedCornerRadius = closedCornerRadius
        self.expandedCornerRadius = expandedCornerRadius
    }

    /// Convenience: build a resolver straight from persisted appearance settings.
    public init(geometry: NotchGeometry, appearance: NotchAppearance) {
        self.init(
            geometry: geometry,
            expandedWidth: CGFloat(appearance.expandedWidth),
            expandedExtraHeight: CGFloat(appearance.expandedExtraHeight),
            hoverScale: CGFloat(appearance.hoverScale),
            closedCornerRadius: CGFloat(appearance.closedCornerRadius),
            expandedCornerRadius: CGFloat(appearance.expandedCornerRadius)
        )
    }

    /// Target morph values for a state.
    public func targets(for state: NotchState) -> NotchMorphValues {
        let closedW = geometry.closedWidth
        let band = geometry.bandHeight
        let floating = geometry.isFloatingIsland

        switch state {
        case .initial:
            return NotchMorphValues(
                width: closedW,
                height: band,
                // Closed hardware notch: small shoulders top, near-square base.
                // Floating island: symmetric capsule.
                topCornerRadius: floating ? band / 2 : closedCornerRadius,
                bottomCornerRadius: floating ? band / 2 : closedCornerRadius
            )

        case .hoverExpanded:
            // Sapphire's scaleFactor is user-adjustable (default 1.10).
            let w = closedW * hoverScale
            let h = band * hoverScale
            return NotchMorphValues(
                width: w,
                height: h,
                topCornerRadius: floating ? h / 2 : closedCornerRadius + 1,
                bottomCornerRadius: floating ? h / 2 : min(16, h / 2)
            )

        case .autoExpanded, .clickExpanded:
            let h = band + expandedExtraHeight
            return NotchMorphValues(
                width: expandedWidth,
                height: h,
                topCornerRadius: floating ? min(expandedCornerRadius, h / 2) : 10,
                bottomCornerRadius: expandedCornerRadius
            )
        }
    }

    /// Frame on screen for a set of morph values, top edge pinned to the
    /// screen's top and horizontally centred. `screen` provides the max-Y.
    public func frame(
        for values: NotchMorphValues,
        on screen: NSScreen,
        topInset: CGFloat = 0
    ) -> NSRect {
        NSRect(
            x: screen.frame.midX - values.width / 2,
            y: screen.frame.maxY - values.height - topInset,
            width: values.width,
            height: values.height
        )
    }
}
