// NotchAppearance.swift — persisted, live-applicable notch appearance settings.
//
// Sapphire's Appearance page exposes a dozen real knobs (expanded notch
// width/height, corner radii, hover scale, spring presets, size overrides).
// Lantern's notch engine already has every one of those parameters; they were
// simply hard-coded. This store makes them user-adjustable and persistent,
// and is the single source of truth the controller reads from.
//
// Every value here maps to a real morph/geometry/spring input — no decorative
// switches. UserDefaults-backed so changes survive relaunch.

import AppKit
import Foundation

public final class NotchAppearance: ObservableObject {

    public static let shared = NotchAppearance()

    // MARK: - Keys

    public enum Keys {
        static let expandedWidth = "lantern.notch.expandedWidth"
        static let expandedExtraHeight = "lantern.notch.expandedExtraHeight"
        static let hoverScale = "lantern.notch.hoverScale"
        static let closedCornerRadius = "lantern.notch.closedCornerRadius"
        static let expandedCornerRadius = "lantern.notch.expandedCornerRadius"
        static let springProfile = "lantern.notch.springProfile"
        static let useCustomSize = "lantern.notch.useCustomSize"
        static let customClosedWidth = "lantern.notch.customClosedWidth"
        static let customBandHeight = "lantern.notch.customBandHeight"
    }

    // MARK: - Valid ranges (used by both UI sliders and persistence clamps)

    public enum Ranges {
        public static let expandedWidth: ClosedRange<Double> = 600...1400
        public static let expandedExtraHeight: ClosedRange<Double> = 40...260
        public static let hoverScale: ClosedRange<Double> = 1.0...1.40
        public static let closedCornerRadius: ClosedRange<Double> = 4...20
        public static let expandedCornerRadius: ClosedRange<Double> = 8...44
        public static let customClosedWidth: ClosedRange<Double> = 120...320
        public static let customBandHeight: ClosedRange<Double> = 20...52
    }

    // MARK: - Defaults (match the engine's previous hard-coded values)

    public enum Defaults {
        static let expandedWidth: Double = 1040
        static let expandedExtraHeight: Double = 105
        static let hoverScale: Double = 1.10
        static let closedCornerRadius: Double = 8
        static let expandedCornerRadius: Double = 24
        static let springProfile: NotchSpringProfile = .snappy
        static let useCustomSize: Bool = false
        static let customClosedWidth: Double = 185
        static let customBandHeight: Double = 32
    }

    // MARK: - Published settings

    /// Width of the fully expanded widget stage.
    @Published public var expandedWidth: Double = Defaults.expandedWidth { didSet { save() } }
    /// Extra height added below the closed band when fully expanded.
    @Published public var expandedExtraHeight: Double = Defaults.expandedExtraHeight { didSet { save() } }
    /// Closed notch swell when the pointer approaches (Sapphire scaleFactor).
    @Published public var hoverScale: Double = Defaults.hoverScale { didSet { save() } }
    /// Corner radius of the closed pill on a hardware notch.
    @Published public var closedCornerRadius: Double = Defaults.closedCornerRadius { didSet { save() } }
    /// Lower corner radius of the fully expanded card.
    @Published public var expandedCornerRadius: Double = Defaults.expandedCornerRadius { didSet { save() } }
    /// Spring feel for every morph transition.
    @Published public var springProfile: NotchSpringProfile = Defaults.springProfile { didSet { save() } }
    /// Override the measured hardware notch size (useful on external displays).
    @Published public var useCustomSize: Bool = Defaults.useCustomSize { didSet { save() } }
    @Published public var customClosedWidth: Double = Defaults.customClosedWidth { didSet { save() } }
    @Published public var customBandHeight: Double = Defaults.customBandHeight { didSet { save() } }

    /// Clamp all numeric settings into their valid ranges. Callers (sliders)
    /// already bind to these ranges; this is the safety net for persisted data.
    public func clampAll() {
        expandedWidth = Self.clamp(expandedWidth, to: Ranges.expandedWidth)
        expandedExtraHeight = Self.clamp(expandedExtraHeight, to: Ranges.expandedExtraHeight)
        hoverScale = Self.clamp(hoverScale, to: Ranges.hoverScale)
        closedCornerRadius = Self.clamp(closedCornerRadius, to: Ranges.closedCornerRadius)
        expandedCornerRadius = Self.clamp(expandedCornerRadius, to: Ranges.expandedCornerRadius)
        customClosedWidth = Self.clamp(customClosedWidth, to: Ranges.customClosedWidth)
        customBandHeight = Self.clamp(customBandHeight, to: Ranges.customBandHeight)
    }

    // MARK: - Init / persistence

    private var isLoading = false
    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    /// Testable initializer with an isolated suite — no shared-state leakage.
    public init(suiteName: String) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
        load()
    }

    private func load() {
        isLoading = true
        expandedWidth = Self.read(Keys.expandedWidth, defaults: defaults, default: Defaults.expandedWidth)
        expandedExtraHeight = Self.read(Keys.expandedExtraHeight, defaults: defaults, default: Defaults.expandedExtraHeight)
        hoverScale = Self.read(Keys.hoverScale, defaults: defaults, default: Defaults.hoverScale)
        closedCornerRadius = Self.read(Keys.closedCornerRadius, defaults: defaults, default: Defaults.closedCornerRadius)
        expandedCornerRadius = Self.read(Keys.expandedCornerRadius, defaults: defaults, default: Defaults.expandedCornerRadius)
        useCustomSize = Self.read(Keys.useCustomSize, defaults: defaults, default: Defaults.useCustomSize)
        customClosedWidth = Self.read(Keys.customClosedWidth, defaults: defaults, default: Defaults.customClosedWidth)
        customBandHeight = Self.read(Keys.customBandHeight, defaults: defaults, default: Defaults.customBandHeight)
        if let raw = defaults.string(forKey: Keys.springProfile),
           let profile = NotchSpringProfile(rawValue: raw) {
            springProfile = profile
        } else {
            springProfile = Defaults.springProfile
        }
        isLoading = false
        clampAll()
    }

    private func save() {
        guard !isLoading else { return }
        defaults.set(expandedWidth, forKey: Keys.expandedWidth)
        defaults.set(expandedExtraHeight, forKey: Keys.expandedExtraHeight)
        defaults.set(hoverScale, forKey: Keys.hoverScale)
        defaults.set(closedCornerRadius, forKey: Keys.closedCornerRadius)
        defaults.set(expandedCornerRadius, forKey: Keys.expandedCornerRadius)
        defaults.set(springProfile.rawValue, forKey: Keys.springProfile)
        defaults.set(useCustomSize, forKey: Keys.useCustomSize)
        defaults.set(customClosedWidth, forKey: Keys.customClosedWidth)
        defaults.set(customBandHeight, forKey: Keys.customBandHeight)
    }

    public func resetAll() {
        expandedWidth = Defaults.expandedWidth
        expandedExtraHeight = Defaults.expandedExtraHeight
        hoverScale = Defaults.hoverScale
        closedCornerRadius = Defaults.closedCornerRadius
        expandedCornerRadius = Defaults.expandedCornerRadius
        springProfile = Defaults.springProfile
        useCustomSize = Defaults.useCustomSize
        customClosedWidth = Defaults.customClosedWidth
        customBandHeight = Defaults.customBandHeight
    }

    /// Apply size overrides to a measured geometry. Returns the input unchanged
    /// when overrides are off, so hardware-notch alignment stays exact by default.
    public func geometryOverride(_ geo: NotchGeometry) -> NotchGeometry {
        guard useCustomSize else { return geo }
        return NotchGeometry(
            cameraWidth: geo.cameraWidth,
            bandHeight: CGFloat(customBandHeight),
            closedWidth: CGFloat(customClosedWidth),
            scale: geo.scale
        )
    }

    // MARK: - Helpers

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }

    private static func read(
        _ key: String, defaults: UserDefaults, default fallback: Double
    ) -> Double {
        let raw = defaults.object(forKey: key) as? Double ?? fallback
        return clamp(raw, to: 0...CGFloat.greatestFiniteMagnitude)
    }

    private static func read(
        _ key: String, defaults: UserDefaults, default fallback: Bool
    ) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }
}

// MARK: - Spring profile presentation

extension NotchSpringProfile {
    public var rawValue: String {
        switch self {
        case .snappy: return "snappy"
        case .fluid:  return "fluid"
        case .bouncy: return "bouncy"
        case .calm:   return "calm"
        }
    }

    public init?(rawValue: String) {
        switch rawValue {
        case "snappy": self = .snappy
        case "fluid":  self = .fluid
        case "bouncy": self = .bouncy
        case "calm":   self = .calm
        default: return nil
        }
    }

    /// Human-readable name + one-line feel description for the settings UI.
    public var displayName: String {
        switch self {
        case .snappy: return "利落"
        case .fluid:  return "顺滑"
        case .bouncy: return "弹性"
        case .calm:   return "舒缓"
        }
    }

    public var feelDescription: String {
        switch self {
        case .snappy: return "快速回弹，几乎没有余震"
        case .fluid:  return "柔和过渡，跟随手指"
        case .bouncy: return "明显回弹，活泼的手感"
        case .calm:   return "最慢最稳，无过冲"
        }
    }
}
