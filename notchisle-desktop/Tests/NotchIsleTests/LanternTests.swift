// LanternTests.swift — Regression + edge-case coverage for the menu panel logic.
//
// These tests specifically target the bugs found during manual QA:
//  - toggles for catalog-only features (no registered service) were dead
//  - rapid repeated toggles must stay consistent
//  - every feature group must render content, none may be empty
//  - enable state must round-trip through UserDefaults

import XCTest
@testable import NotchIsle

final class LanternTests: XCTestCase {

    private let runtime = FeatureRuntime.shared

    override func setUp() {
        super.setUp()
        // Start from a clean slate for every test — clear all feature prefs.
        for feature in AppFeature.allCases {
            UserDefaults.standard.removeObject(
                forKey: DefaultsKey.featureEnabledKey(feature.rawValue)
            )
        }
        // Disable everything that might be left active from a prior test.
        for feature in Array(runtime.activeFeatures) {
            runtime.stop(feature)
        }
    }

    override func tearDown() {
        for feature in Array(runtime.activeFeatures) {
            runtime.stop(feature)
        }
        super.tearDown()
    }

    // MARK: - Toggle correctness (the reported bug)

    /// pasteAsPlainText / syncClipboardAcrossDevices have NO registered service.
    /// Before the fix, start()/stop() early-returned on a missing service so the
    /// switch never changed state. Every catalog feature must now toggle.
    func testEveryFeatureCanToggleWithoutAService() {
        for feature in AppFeature.allCases {
            let meta = FeatureCatalog.shared.metadata(for: feature)
            XCTAssertFalse(runtime.activeFeatures.contains(feature),
                           "\(feature.rawValue) should start inactive")

            runtime.toggle(feature)

            // One-shot actions never latch into activeFeatures.
            if meta.isAction {
                XCTAssertFalse(runtime.activeFeatures.contains(feature),
                               "\(feature.rawValue) is an action — must not latch")
                continue
            }

            // Permission-gated stateful features must not activate before
            // their macOS permission is granted (the gate asks instead).
            let gated = meta.requiresPermission != nil
                && meta.requiresPermission != .none
                && !Permissions.shared.isGranted(meta.requiresPermission!)
            if gated {
                XCTAssertFalse(runtime.activeFeatures.contains(feature),
                               "\(feature.rawValue) is permission-gated — must stay inactive")
            } else {
                XCTAssertTrue(runtime.activeFeatures.contains(feature),
                              "toggle ON failed for \(feature.rawValue) (dead switch regression)")
                runtime.toggle(feature)
                XCTAssertFalse(runtime.activeFeatures.contains(feature),
                               "toggle OFF failed for \(feature.rawValue)")
            }
        }
    }

    /// A permission-gated action must not fire its binding until the macOS
    /// permission is granted — the gate requests the permission instead.
    func testPermissionGateBlocksActionWithoutGrant() {
        let perm = FeatureCatalog.shared.metadata(for: .windowSnap).requiresPermission
        XCTAssertEqual(perm, .accessibility,
                       "windowSnap runs System Events — it must be AX-gated")

        var bindingFired = false
        runtime.register(.windowSnap,
                         service: PreferenceToggleService(feature: .windowSnap, on: {}, off: {}),
                         binding: { bindingFired = true })
        defer { runtime.unregister(.windowSnap) }

        runtime.performAction(.windowSnap)
        if Permissions.shared.isGranted(.accessibility) {
            XCTAssertTrue(bindingFired, "granted AX → binding should run")
        } else {
            XCTAssertFalse(bindingFired, "ungranted AX → gate must block the binding")
        }
    }

    /// The island gained customizable slots — each must be a stateful toggle
    /// in the dynamicIsland group so the panel can switch it.
    func testIslandSlotFeaturesAreStatefulToggles() {
        let slots: [AppFeature] = [
            .dynamicIslandShowVolume, .dynamicIslandShowTime, .dynamicIslandShowDate,
            .dynamicIslandShowMemory, .dynamicIslandShowNetwork, .dynamicIslandShowWeather,
        ]
        for slot in slots {
            XCTAssertEqual(slot.group, .dynamicIsland,
                           "\(slot.rawValue) must live in the island group")
            XCTAssertFalse(FeatureCatalog.shared.metadata(for: slot).isAction,
                           "\(slot.rawValue) must be a persistent toggle")
            XCTAssertTrue(FeatureCatalog.shared.metadata(for: slot).installedByDefault)
        }
    }

    /// Open-Meteo payload parsing and WMO→SF-Symbol mapping are pure
    /// functions — pin them so the island's weather slot stays honest.
    func testWeatherParsingAndSymbolMapping() {
        let json = #"{"current":{"temperature_2m":18.4,"weather_code":63}}"#
        let parsed = IslandWeatherService.parse(json.data(using: .utf8)!)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed!.temp, 18.4, accuracy: 0.001)
        XCTAssertEqual(parsed!.code, 63)
        XCTAssertNil(IslandWeatherService.parse(Data("{}".utf8)))
        XCTAssertEqual(IslandWeatherService.symbol(for: 0), "sun.max.fill")
        XCTAssertEqual(IslandWeatherService.symbol(for: 63), "cloud.rain.fill")
        XCTAssertEqual(IslandWeatherService.symbol(for: 999), "cloud.fill")
    }

    /// The island hid the battery because macOS 27 renamed the IOKit.ps keys
    /// and reshaped the blob. The parser must accept BOTH spellings.
    func testBatteryParserUnderstandsBothMacOSShapes() {
        let modern: [String: Any] = [
            "Is Present": true, "Current Capacity": 80, "Max Capacity": 100,
            "Is Charging": false, "Power Source State": "AC Power",
        ]
        let legacy: [String: Any] = [
            "Is Present": true, "CurrentCapacity": 55, "MaxCapacity": 100,
            "Power Source State": "AC Power",
        ]
        XCTAssertEqual(MetricMath.battery(from: modern)?.percent, 80.0)
        XCTAssertEqual(MetricMath.battery(from: modern)?.charging, false)
        XCTAssertEqual(MetricMath.battery(from: legacy)?.percent, 55.0)
        XCTAssertEqual(MetricMath.battery(from: legacy)?.charging, true)
        XCTAssertNil(MetricMath.battery(from: ["CurrentCapacity": 50]))
        XCTAssertNil(MetricMath.battery(from: ["CurrentCapacity": 50, "MaxCapacity": 0]))
    }

    /// Specifically pin the three Clipboard features from the screenshot.
    func testClipboardGroupSwitchesAreLive() {
        let clipboardFeatures: [AppFeature] = [
            .clipboardHistory, .pasteAsPlainText, .syncClipboardAcrossDevices
        ]
        for feature in clipboardFeatures {
            runtime.toggle(feature)
            XCTAssertTrue(runtime.activeFeatures.contains(feature),
                          "\(feature.rawValue) switch is dead")
        }
        XCTAssertEqual(runtime.activeFeatures.count, 3)
    }

    // MARK: - Extreme / stress cases

    /// Rapid alternating toggles must always converge to the parity of the
    /// click count — no stuck state, no duplicated insert/remove.
    func testRapidRepeatedToggleStaysConsistent() {
        let feature: AppFeature = .pasteAsPlainText
        for i in 1...101 { // odd count → ends enabled
            runtime.toggle(feature)
            XCTAssertEqual(
                runtime.activeFeatures.contains(feature),
                i % 2 == 1,
                "state diverged after \(i) rapid toggles"
            )
        }
    }

    /// Calling start/stop twice must be idempotent (no crash, no double state).
    func testRepeatedStartAndStopAreIdempotent() {
        let feature: AppFeature = .syncClipboardAcrossDevices
        runtime.start(feature)
        runtime.start(feature)
        XCTAssertTrue(runtime.activeFeatures.contains(feature))
        runtime.stop(feature)
        runtime.stop(feature)
        XCTAssertFalse(runtime.activeFeatures.contains(feature))
    }

    // MARK: - Group / layout invariants

    /// A group rendered with zero features shows the empty placeholder, but
    /// with the current catalog every group should actually have content.
    func testNoFeatureGroupIsEmpty() {
        for group in FeatureGroup.allCases {
            let features = runtime.orderedFeatures(in: group)
            XCTAssertFalse(features.isEmpty, "group \(group.rawValue) is empty")
        }
    }

    /// Every feature is classified into exactly one group, and appears in it.
    func testEveryFeatureAppearsInItsOwnGroup() {
        for feature in AppFeature.allCases {
            let groupFeatures = runtime.orderedFeatures(in: feature.group)
            XCTAssertTrue(groupFeatures.contains(feature),
                          "\(feature.rawValue) missing from group \(feature.group.rawValue)")
        }
    }

    /// Group ordering is stable (no duplicates, deterministic priority sort).
    func testOrderedFeaturesAreUniqueAndStable() {
        for group in FeatureGroup.allCases {
            let first = runtime.orderedFeatures(in: group)
            let second = runtime.orderedFeatures(in: group)
            XCTAssertEqual(first, second, "unstable ordering in \(group.rawValue)")
            XCTAssertEqual(Set(first).count, first.count, "duplicate features in \(group.rawValue)")
        }
    }

    /// Short labels must be single words short enough for the 360pt tab bar.
    func testShortLabelsAreCompact() {
        for group in FeatureGroup.allCases {
            XCTAssertLessThanOrEqual(
                group.shortLabel.count, 10,
                "\(group.rawValue) short label too long: \(group.shortLabel)"
            )
        }
    }

    // MARK: - Persistence round-trip

    /// Toggling must persist immediately so state survives a relaunch.
    func testTogglePersistsToUserDefaults() {
        let feature: AppFeature = .pasteAsPlainText
        let key = DefaultsKey.featureEnabledKey(feature.rawValue)

        runtime.toggle(feature)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: key),
                      "enabled state was not persisted")

        runtime.toggle(feature)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: key),
                       "disabled state was not persisted")
    }

    /// syncFromDefaults must restore persisted enabled features.
    func testSyncFromDefaultsRestoresState() {
        let feature: AppFeature = .syncClipboardAcrossDevices
        UserDefaults.standard.set(true, forKey: DefaultsKey.featureEnabledKey(feature.rawValue))

        runtime.syncFromDefaults()
        XCTAssertTrue(runtime.activeFeatures.contains(feature),
                      "persisted enabled feature was not restored")
    }

    // MARK: - Metadata edge cases

    /// PermissionType.none must be treated as always granted (the earlier
    /// ambiguity with Optional.none could mark a feature unavailable).
    func testNonePermissionIsAlwaysAvailable() {
        XCTAssertTrue(Permissions.shared.isGranted(.none))
        XCTAssertTrue(FeatureCatalog.shared.isAvailable(.syncClipboardAcrossDevices),
                      "a .none-permission feature should not be gated")
    }

    /// Unknown/default metadata must not crash or gate a feature.
    func testCatalogMetadataLookupAlwaysReturnsAValue() {
        for feature in AppFeature.allCases {
            let meta = FeatureCatalog.shared.metadata(for: feature)
            XCTAssertGreaterThanOrEqual(meta.displayPriority, 0)
        }
    }

    // MARK: - Panel placement (off-screen regression)

    /// The old code set the origin to visibleFrame.maxX/maxY, placing the
    /// entire panel off-screen. Every computed origin must fit fully.
    func testPanelAlwaysFullyOnScreen() {
        let cases: [(CGRect, CGFloat?, CGFloat?)] = [
            (CGRect(x: 0, y: 0, width: 1440, height: 900), 1350, 880),
            (CGRect(x: 0, y: 0, width: 1440, height: 900), 720, 880),
            (CGRect(x: 0, y: 0, width: 1440, height: 900), 10, 880),
            (CGRect(x: 0, y: 0, width: 1440, height: 900), 1435, 880),
            (CGRect(x: 0, y: 0, width: 1440, height: 900), nil, nil),
            (CGRect(x: 0, y: 0, width: 1024, height: 768), 1000, 748),
            (CGRect(x: 0, y: 0, width: 300, height: 200), 150, 190),
            (CGRect(x: 0, y: 25, width: 1440, height: 850), 1400, 870),
        ]
        for (screen, ax, ay) in cases {
            let origin = PanelLayout.origin(in: screen, anchorMidX: ax, anchorMinY: ay)
            XCTAssertTrue(PanelLayout.isFullyVisible(origin: origin, in: screen),
                          "panel off-screen for \(screen) anchor=\(String(describing: ax))")
        }
    }
}
