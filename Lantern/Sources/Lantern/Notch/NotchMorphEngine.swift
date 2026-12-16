// NotchMorphEngine.swift — multi-channel spring morph engine, distilled from
// Sapphire's NotchMorphSpringStepper + NotchMorphEngine.
//
// The notch does not jump between sizes: four independent channels (width,
// height, top corner, bottom corner) each run their own damped spring toward
// a target. A display-paced timer advances every channel with a fixed
// sub-step, so the pill flows smoothly into the expanded card and back.
//
// Sapphire drives this through CAKeyframeAnimation + CVDisplayLink timelines;
// that buys frame-perfect CA interpolation but is hundreds of lines. Lantern
// uses a 60fps Timer with 5 fixed sub-steps per frame (300 steps/sec — the
// same rate Sapphire's stepper uses) — visually equivalent, far smaller.

import AppKit
import CoreGraphics
import Foundation

// MARK: - Morph values

/// The four animatable dimensions of the notch, sampled at one instant.
public struct NotchMorphValues: Equatable, Sendable {
    public var width: CGFloat
    public var height: CGFloat
    public var topCornerRadius: CGFloat
    public var bottomCornerRadius: CGFloat

    public init(
        width: CGFloat,
        height: CGFloat,
        topCornerRadius: CGFloat,
        bottomCornerRadius: CGFloat
    ) {
        self.width = width
        self.height = height
        self.topCornerRadius = topCornerRadius
        self.bottomCornerRadius = bottomCornerRadius
    }
}

// MARK: - Spring profile

/// Named animation profiles, mirroring Sapphire's snappy/fluid/bouncy/calm.
public enum NotchSpringProfile: Hashable, Sendable {
    case snappy
    case fluid
    case bouncy
    case calm

    public var response: Double {
        switch self {
        case .snappy: return 0.32
        case .fluid:  return 0.42
        case .bouncy: return 0.40
        case .calm:   return 0.55
        }
    }

    public var dampingFraction: Double {
        switch self {
        case .snappy: return 0.70
        case .fluid:  return 0.90
        case .bouncy: return 0.45
        case .calm:   return 1.00
        }
    }
}

// MARK: - Single-channel spring integrator

/// One damped spring. Direct port of Sapphire's NotchMorphSpringStepper math:
/// k = (2π/response)², c = 4π·damping/response, semi-implicit Euler at 300Hz.
private struct SpringChannel {
    private var position: Double
    private var velocity: Double = 0
    private var target: Double
    private var stiffness: Double
    private var damping: Double

    static let stepsPerSecond: Double = 300
    static let step: Double = 1 / stepsPerSecond
    static let settleThreshold: Double = 0.06

    init(value: CGFloat, profile: NotchSpringProfile) {
        position = Double(value)
        target = Double(value)
        stiffness = 0
        damping = 0
        configure(profile: profile)
    }

    mutating func configure(profile: NotchSpringProfile) {
        let r = max(profile.response, 0.0001)
        stiffness = pow(2 * .pi / r, 2)
        damping = 4 * .pi * profile.dampingFraction / r
    }

    mutating func setTarget(_ newValue: CGFloat) {
        target = Double(newValue)
    }

    /// Advance `subSteps` fixed sub-steps; returns false once settled.
    mutating func advance(subSteps: Int) -> Bool {
        for _ in 0..<max(0, subSteps) {
            let acceleration = -stiffness * (position - target) - damping * velocity
            velocity += acceleration * Self.step
            position += velocity * Self.step
        }
        let acceleration = -stiffness * (position - target) - damping * velocity
        let moving = abs(acceleration) > Self.settleThreshold
            || abs(velocity) > Self.settleThreshold
            || abs(position - target) > Self.settleThreshold
        if !moving {
            // Snap exactly onto the target to avoid an eternal 0.01pt wobble.
            position = target
            velocity = 0
        }
        return moving
    }

    var value: CGFloat { CGFloat(position) }
}

// MARK: - Engine

@MainActor
public final class NotchMorphEngine {

    /// Current sampled values. The render callback receives a copy each frame.
    public private(set) var values: NotchMorphValues

    /// Called on every animation frame with freshly sampled values, and once
    /// when the motion settles. The controller uses it to setFrame the window
    /// and rebuild the SwiftUI shape.
    public var onFrame: ((NotchMorphValues) -> Void)?

    private var widthChannel: SpringChannel
    private var heightChannel: SpringChannel
    private var topCornerChannel: SpringChannel
    private var bottomCornerChannel: SpringChannel

    private var timer: Timer?
    private var profile: NotchSpringProfile

    /// Fixed sub-steps per 60fps frame → 300 steps/sec (Sapphire's rate).
    private static let subStepsPerFrame = 5

    public init(initial: NotchMorphValues, profile: NotchSpringProfile = .snappy) {
        self.values = initial
        self.profile = profile
        widthChannel = SpringChannel(value: initial.width, profile: profile)
        heightChannel = SpringChannel(value: initial.height, profile: profile)
        topCornerChannel = SpringChannel(value: initial.topCornerRadius, profile: profile)
        bottomCornerChannel = SpringChannel(value: initial.bottomCornerRadius, profile: profile)
    }

    deinit {
        timer?.invalidate()
    }

    /// Retarget all four channels at once. Starts the timer if idle.
    public func morph(to target: NotchMorphValues) {
        widthChannel.setTarget(target.width)
        heightChannel.setTarget(target.height)
        topCornerChannel.setTarget(target.topCornerRadius)
        bottomCornerChannel.setTarget(target.bottomCornerRadius)
        startTimerIfNeeded()
    }

    /// Jump without animation — used on first layout and display changes.
    public func snap(to value: NotchMorphValues) {
        stopTimer()
        widthChannel = SpringChannel(value: value.width, profile: profile)
        heightChannel = SpringChannel(value: value.height, profile: profile)
        topCornerChannel = SpringChannel(value: value.topCornerRadius, profile: profile)
        bottomCornerChannel = SpringChannel(value: value.bottomCornerRadius, profile: profile)
        values = value
        onFrame?(value)
    }

    /// Switch the spring feel. Reconfigures live channels without resetting
    /// their current position, so changing profiles mid-morph stays smooth.
    public func setProfile(_ newProfile: NotchSpringProfile) {
        profile = newProfile
        widthChannel.configure(profile: newProfile)
        heightChannel.configure(profile: newProfile)
        topCornerChannel.configure(profile: newProfile)
        bottomCornerChannel.configure(profile: newProfile)
    }

    public var isAnimating: Bool { timer != nil }

    // MARK: - Timer

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60.0, target: self,
                      selector: #selector(tick), userInfo: nil, repeats: true)
        timer = t
        // Common mode keeps the morph alive during mouse drags / tracking.
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private nonisolated func tick() {
        Task { @MainActor [weak self] in
            self?.step()
        }
    }

    private func step() {
        // Advance every channel unconditionally — no short-circuit.
        let w = widthChannel.advance(subSteps: Self.subStepsPerFrame)
        let h = heightChannel.advance(subSteps: Self.subStepsPerFrame)
        let t = topCornerChannel.advance(subSteps: Self.subStepsPerFrame)
        let b = bottomCornerChannel.advance(subSteps: Self.subStepsPerFrame)

        values = NotchMorphValues(
            width: widthChannel.value,
            height: heightChannel.value,
            topCornerRadius: topCornerChannel.value,
            bottomCornerRadius: bottomCornerChannel.value
        )
        onFrame?(values)

        if !(w || h || t || b) {
            stopTimer()
        }
    }
}
