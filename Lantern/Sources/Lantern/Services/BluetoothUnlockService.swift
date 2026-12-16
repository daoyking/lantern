// BluetoothUnlockService.swift — Sapphire "Bluetooth Unlock" subset
//
// Uses a trusted Bluetooth device (typically your phone) as a proximity key
// for Lantern's own panel lock: when the device is near, the Face Lock gate
// is satisfied; when it leaves, the gate re-arms.
//
// HONEST SCOPE: this unlocks LANTERN'S PANEL, not the macOS login screen.
// System-level unlock needs a privileged helper / private API (Sapphire ships
// one); Lantern deliberately stays inside public APIs.

import AppKit
import Combine
import Foundation

final class BluetoothUnlockService: BaseFeatureService {

    static let shared = BluetoothUnlockService(feature: .bluetoothUnlock)

    // MARK: - Published state

    @Published public private(set) var trustedDeviceID: UUID?
    @Published public private(set) var trustedDeviceName: String?
    @Published public private(set) var isNear = false
    @Published public private(set) var lastRSSI: Int?
    @Published public private(set) var statusText: String?

    /// Devices currently seen by the radar — candidate list for the UI.
    var knownDevices: [BTRadarEntry] { radar.entries }

    // MARK: - Settings

    private static let kDeviceID = "trustedDeviceID"
    private static let kDeviceName = "trustedDeviceName"
    private static let kThreshold = "rssiThreshold"
    private static let kUnlockOnNear = "unlockOnNear"
    private static let kLockOnFar = "lockOnFar"

    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.bluetoothUnlock.rawValue, key: k)
    }

    /// Signal strength considered "near". -55 is roughly 1–2 m for a phone.
    var rssiThreshold: Int {
        get {
            let v = defaults.integer(forKey: key(Self.kThreshold))
            return v == 0 ? -55 : v
        }
        set { defaults.set(newValue, forKey: key(Self.kThreshold)); objectWillChange.send(); evaluate() }
    }
    var unlockOnNear: Bool {
        get { defaults.object(forKey: key(Self.kUnlockOnNear)) as? Bool ?? true }
        set { defaults.set(newValue, forKey: key(Self.kUnlockOnNear)); objectWillChange.send(); evaluate() }
    }
    var lockOnFar: Bool {
        get { defaults.object(forKey: key(Self.kLockOnFar)) as? Bool ?? true }
        set { defaults.set(newValue, forKey: key(Self.kLockOnFar)); objectWillChange.send(); evaluate() }
    }

    private let radar = BluetoothRadarService.shared
    private var cancellable: AnyCancellable?
    private var farSince: Date?
    private static let farGrace: TimeInterval = 15  // avoid flapping on RSSI jitter

    override init(feature: AppFeature) { super.init(feature: feature) }

    override public func start() throws {
        trustedDeviceID = defaults.string(forKey: key(Self.kDeviceID)).flatMap(UUID.init(uuidString:))
        trustedDeviceName = defaults.string(forKey: key(Self.kDeviceName))
        statusText = nil
        isNear = false
        farSince = nil

        // Observe the existing radar's entry stream instead of opening a
        // second CBCentralManager (one permission prompt, one scan).
        cancellable = radar.$entries
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.evaluate() }

        // The radar service only scans while its own feature is on. If the
        // user enabled Bluetooth Unlock but not the radar, scan on our own
        // by starting the radar service for the duration.
        startRadarIfNeeded()
    }

    override public func stop() throws {
        cancellable?.cancel(); cancellable = nil
        isNear = false
        farSince = nil
        statusText = nil
        // Re-arm the panel gate when proximity unlocking goes away.
        FaceIDService.lastVerifiedAt = nil
    }

    deinit { cancellable?.cancel() }

    private func startRadarIfNeeded() {
        let radarOn = UserDefaults.standard.bool(
            forKey: DefaultsKey.featureEnabledKey(AppFeature.bluetoothRadar.rawValue))
        if !radarOn { try? radar.start() }
    }

    // MARK: - Device selection

    func trust(_ entry: BTRadarEntry) {
        trustedDeviceID = entry.id
        trustedDeviceName = entry.name
        defaults.set(entry.id.uuidString, forKey: key(Self.kDeviceID))
        defaults.set(entry.name, forKey: key(Self.kDeviceName))
        farSince = nil
        evaluate()
        objectWillChange.send()
    }

    func forgetDevice() {
        trustedDeviceID = nil
        trustedDeviceName = nil
        defaults.removeObject(forKey: key(Self.kDeviceID))
        defaults.removeObject(forKey: key(Self.kDeviceName))
        isNear = false
        FaceIDService.lastVerifiedAt = nil
        objectWillChange.send()
    }

    // MARK: - Proximity evaluation

    private func evaluate() {
        guard let id = trustedDeviceID else {
            statusText = L("btunlock.noDevice", "No trusted device selected.")
            return
        }
        guard let entry = radar.entries.first(where: { $0.id == id }) else {
            lastRSSI = nil
            handleFar()
            return
        }
        lastRSSI = entry.rssi
        if entry.rssi >= rssiThreshold {
            handleNear()
        } else {
            handleFar()
        }
    }

    private func handleNear() {
        farSince = nil
        guard !isNear else { return }
        isNear = true
        statusText = L("btunlock.near", "Trusted device is near — panel unlocked.")
        if unlockOnNear {
            // Satisfy the Face Lock gate: mark verified now.
            FaceIDService.lastVerifiedAt = Date()
        }
    }

    private func handleFar() {
        guard isNear else { return }
        if farSince == nil { farSince = Date() }
        guard let since = farSince, Date().timeIntervalSince(since) >= Self.farGrace else { return }
        isNear = false
        statusText = L("btunlock.far", "Trusted device left — panel locked.")
        if lockOnFar {
            FaceIDService.lastVerifiedAt = nil
        }
    }
}
