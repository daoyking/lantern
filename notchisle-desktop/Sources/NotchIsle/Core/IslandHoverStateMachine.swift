// IslandHoverStateMachine.swift — notch panel hover/click presentation logic
//
// Pure decision core for the island's expand/collapse interaction. No timers
// live here: the host (DynamicIslandService) drives it with injected `now`
// values — events call in immediately, a 10 Hz heartbeat calls tick(now:) —
// which makes every timing rule unit-testable to the millisecond.
//
// Interaction model (hand-tuned against Sapphire's measured feel, but the
// implementation is our own):
//  - Hovering the slab starts an INTENT delay: a mouse passing over the
//    menu-bar strip must not pop the panel open; only a deliberate dwell does.
//  - Leaving an open panel starts a GRACE window: a brief exit (or the
//    window resizing under the cursor) cancels the collapse if the cursor
//    returns in time. Click-opened panels get a longer grace than
//    hover-opened ones, and a slider/press released outside the panel gets
//    handled by the caller keeping the pointer logically inside.
//  - A click during hover promotes the panel to "pinned" (user explicitly
//    wants to stay); clicking a pinned panel collapses it.

import Foundation

/// Decision-only state machine for the island's presentation.
/// Thread-safety contract: all methods are called on the main thread.
struct IslandHoverStateMachine {

    // MARK: - States & actions

    enum Mode: Equatable {
        case idle           // collapsed, no pointer nearby
        case intent         // pointer on the slab, dwell delay running
        case hoverOpen      // expanded via hover (auto-collapse on exit)
        case pinnedOpen     // expanded via click (longer grace on exit)
        case exitingHover   // hoverOpen + pointer left, grace running
        case exitingPinned  // pinnedOpen + pointer left, grace running
    }

    /// What the host should do after each call.
    enum Action: Equatable {
        case none
        case expandHover    // open in hover form (no permission prompts)
        case expandPinned   // open in pinned form (user gesture: may prompt)
        case collapse       // close the panel
    }

    // MARK: - Timing parameters (seconds; settings may override intentDelay)

    /// Dwell required before hover expansion fires. A cursor sweeping across
    /// the slab within this window never opens the panel.
    var intentDelay: TimeInterval = 0.18
    /// Grace after the pointer leaves a hover-open panel.
    var hoverExitGrace: TimeInterval = 0.25
    /// Grace after the pointer leaves a click-open panel — longer because
    /// the user pinned it deliberately.
    var pinnedExitGrace: TimeInterval = 0.50

    // MARK: - Observable state

    private(set) var mode: Mode = .idle
    /// When the running timer (intent or exit grace) fires; nil = no timer.
    private(set) var deadline: Date?

    var expanded: Bool {
        switch mode {
        case .hoverOpen, .pinnedOpen, .exitingHover, .exitingPinned: return true
        case .idle, .intent: return false
        }
    }

    /// True while the panel was opened (or is still open) via an explicit click.
    var pinned: Bool {
        switch mode {
        case .pinnedOpen, .exitingPinned: return true
        case .idle, .intent, .hoverOpen, .exitingHover: return false
        }
    }

    /// True while a collapse is pending (pointer left, grace running) — the
    /// host keeps rendering the expanded content during this window.
    var collapsePending: Bool {
        mode == .exitingHover || mode == .exitingPinned
    }

    // MARK: - Events

    /// Pointer entered the island's bounds (or re-entered during grace).
    mutating func enterHover(now: Date) -> Action {
        switch mode {
        case .idle:
            mode = .intent
            deadline = now.addingTimeInterval(intentDelay)
            return .none
        case .exitingHover:
            mode = .hoverOpen          // back in time → cancel the collapse
            deadline = nil
            return .none
        case .exitingPinned:
            mode = .pinnedOpen
            deadline = nil
            return .none
        case .intent:
            // Re-enter should not restart the dwell (a jittery pointer
            // would otherwise never accumulate intent).
            return .none
        case .hoverOpen, .pinnedOpen:
            return .none
        }
    }

    /// Pointer left the island's bounds.
    mutating func exitHover(now: Date) -> Action {
        switch mode {
        case .intent:
            mode = .idle               // swept past: cancel the dwell
            deadline = nil
            return .none
        case .hoverOpen:
            mode = .exitingHover
            deadline = now.addingTimeInterval(hoverExitGrace)
            return .none
        case .pinnedOpen:
            mode = .exitingPinned
            deadline = now.addingTimeInterval(pinnedExitGrace)
            return .none
        case .exitingHover:
            // Duplicate exit (window resize, tracking glitch): refresh the
            // grace rather than letting a stale earlier deadline fire early.
            deadline = now.addingTimeInterval(hoverExitGrace)
            return .none
        case .exitingPinned:
            deadline = now.addingTimeInterval(pinnedExitGrace)
            return .none
        case .idle:
            return .none
        }
    }

    /// The slab/panel was clicked.
    mutating func click(now: Date) -> Action {
        switch mode {
        case .idle, .intent:
            mode = .pinnedOpen         // explicit click pins the panel open
            deadline = nil
            return .expandPinned
        case .hoverOpen:
            mode = .pinnedOpen         // hover-open → click promotes to pinned
            deadline = nil
            return .none
        case .exitingHover, .exitingPinned:
            mode = .pinnedOpen         // clicked during grace: keep it open, pinned
            deadline = nil
            return .none
        case .pinnedOpen:
            mode = .idle               // second click on a pinned panel closes it
            deadline = nil
            return .collapse
        }
    }

    /// Heartbeat — fires due deadlines. Call at ~10 Hz while `expanded ||
    /// deadline != nil`, and once after every event call.
    mutating func tick(now: Date) -> Action {
        switch mode {
        case .intent:
            if let d = deadline, now >= d {
                mode = .hoverOpen
                deadline = nil
                return .expandHover
            }
            return .none
        case .exitingHover:
            if let d = deadline, now >= d {
                mode = .idle
                deadline = nil
                return .collapse
            }
            return .none
        case .exitingPinned:
            if let d = deadline, now >= d {
                mode = .idle
                deadline = nil
                return .collapse
            }
            return .none
        case .idle, .hoverOpen, .pinnedOpen:
            return .none
        }
    }

    /// Immediate close demanded by the host (manual hide, shutdown, feature
    /// stopped). Ignores grace windows.
    mutating func forceCollapse() -> Action {
        guard expanded || mode == .intent else { return .none }
        mode = .idle
        deadline = nil
        return .collapse
    }

    /// Settings change: apply a new intent delay. If the dwell is running it
    /// reschedules from `now` so the slider feels live.
    mutating func setIntentDelay(_ seconds: TimeInterval, now: Date) {
        intentDelay = max(0.05, seconds)
        if mode == .intent, let d = deadline {
            // Keep the remaining time, not the absolute old deadline.
            let remaining = max(0, d.timeIntervalSince(now))
            deadline = now.addingTimeInterval(min(remaining, intentDelay))
        }
    }
}
