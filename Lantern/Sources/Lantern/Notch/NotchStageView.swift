// NotchStageView.swift — the SwiftUI content plane hosted in the notch window.
// Distilled from Sapphire's NotchStageView + NotchSurfaceHostView.
//
// It renders the morphable NotchShape as a background and lays out whatever
// content the controller supplies. In the closed state it is a black slab
// indistinguishable from the hardware notch; expanded, it becomes a frosted
// card with the content inside. The stage owns no telemetry or feature logic.

import SwiftUI

public struct NotchStageView<Content: View>: View {

    /// Live morph values from the engine, observed every frame.
    public let values: NotchMorphValues
    /// Current state, used only for content visibility / chrome styling.
    public let state: NotchState
    /// Whether this display uses a floating island (symmetric capsule shape).
    public let isFloatingIsland: Bool
    /// The feature content (widgets, metrics, cards) supplied by the owner.
    public let content: Content

    public init(
        values: NotchMorphValues,
        state: NotchState,
        isFloatingIsland: Bool,
        @ViewBuilder content: () -> Content
    ) {
        self.values = values
        self.state = state
        self.isFloatingIsland = isFloatingIsland
        self.content = content()
    }

    /// Content is only legible once the panel has grown past the closed band.
    private var showsContent: Bool {
        state == .autoExpanded || state == .clickExpanded
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // Background silhouette. Closed = near-black slab (the notch
            // illusion); expanded = frosted glass card with a soft border.
            NotchShape(
                bottomCornerRadius: values.bottomCornerRadius,
                topCornerRadius: values.topCornerRadius,
                isFloatingIsland: isFloatingIsland
            )
            .fill(Color.black.opacity(showsContent ? 0.97 : 0.98))
            .overlay(
                NotchShape(
                    bottomCornerRadius: values.bottomCornerRadius,
                    topCornerRadius: values.topCornerRadius,
                    isFloatingIsland: isFloatingIsland
                )
                .stroke(
                    Color.white.opacity(showsContent ? 0.10 : 0),
                    lineWidth: 0.5
                )
            )
            .shadow(
                color: showsContent ? .black.opacity(0.45) : .clear,
                radius: 12, y: 4
            )

            if showsContent {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, values.topCornerRadius + 6)
                    .transition(.opacity)
            }
        }
        // The stage fills the whole panel; hit-testing uses the shape so the
        // transparent corners do not swallow clicks meant for apps behind.
        .frame(width: values.width, height: values.height)
        .contentShape(
            NotchShape(
                bottomCornerRadius: values.bottomCornerRadius,
                topCornerRadius: values.topCornerRadius,
                isFloatingIsland: isFloatingIsland
            )
        )
        .environment(\.colorScheme, .dark)
    }
}
