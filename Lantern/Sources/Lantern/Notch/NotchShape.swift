// NotchShape.swift — the morphable notch silhouette, distilled from Sapphire's
// CustomNotchShape.
//
// Two visual modes:
//   • hardware notch: top corners are small "shoulders" that tuck under the
//     menu bar, bottom corners are large and grow as the panel expands.
//   • floating island (no hardware notch): a symmetric capsule.
//
// Both corner radii are wrapped in AnimatablePair so SwiftUI can interpolate
// them independently during a morph — that is what makes the closed pill
// flow into the expanded card instead of popping between two shapes.

import CoreGraphics
import SwiftUI

public struct NotchShape: Shape, Hashable {

    /// Radius of the two bottom corners. Grows on expansion.
    public var bottomCornerRadius: CGFloat
    /// Radius of the two top "shoulder" corners. Stays small when closed.
    public var topCornerRadius: CGFloat
    /// A symmetric capsule for displays without a hardware notch.
    public var isFloatingIsland: Bool

    public init(
        bottomCornerRadius: CGFloat,
        topCornerRadius: CGFloat,
        isFloatingIsland: Bool = false
    ) {
        self.bottomCornerRadius = bottomCornerRadius
        self.topCornerRadius = topCornerRadius
        self.isFloatingIsland = isFloatingIsland
    }

    /// Two animatable channels. SwiftUI drives both during a transition, so
    /// a single `withAnimation` morphs shoulders and base together.
    public var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite,
              rect.width > 0, rect.height > 0 else { return Path() }
        return isFloatingIsland ? islandPath(in: rect) : hardwarePath(in: rect)
    }

    // MARK: - Hardware notch

    private func hardwarePath(in rect: CGRect) -> Path {
        // Clamp every radius against the box so no arc can overshoot.
        let maxR = min(rect.width / 2, rect.height / 2)
        let top = min(max(0, topCornerRadius), maxR)
        let bottom = min(max(0, bottomCornerRadius), maxR)

        var path = Path()
        // Top-left shoulder: start at the very top edge and curve inward.
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + top, y: rect.minY + top),
            control: CGPoint(x: rect.minX + top, y: rect.minY)
        )
        // Left wall down to where the bottom corner begins.
        path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
        if bottom > 0 {
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY),
                control: CGPoint(x: rect.minX + top, y: rect.maxY)
            )
        } else {
            path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY))
        }
        // Bottom edge.
        path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
        if bottom > 0 {
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom),
                control: CGPoint(x: rect.maxX - top, y: rect.maxY)
            )
        } else {
            path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.maxY))
        }
        // Right wall up to the top-right shoulder.
        path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - top, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }

    // MARK: - Floating island (notchless display)

    private func islandPath(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }
}
