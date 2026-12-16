// AppLockService.swift — Sapphire "App Lock" subset
//
// Locks chosen apps behind LocalAuthentication (Touch ID / device password).
// When a protected app activates and the gate is armed, we authenticate; on
// failure the app is hidden again. No password is stored by Lantern — the
// system's own Secure Enclave / passcode path does the verification.
//
// Behaviour mirrors Sapphire's App Lock settings:
//   • protected app list (bundle identifiers)
//   • re-lock when switching away from a protected app
//   • re-lock after sleep / screensaver
//   • re-lock after an idle interval
//   • give up after N failed attempts (stop intercepting until re-armed)

import AppKit
import Foundation
import LocalAuthentication

final class AppLockService: BaseFeatureService {

    static let shared = AppLockService(feature: .appLock)

    // MARK: - Published state (observed by the panel UI)

    @Published public private(set) var protectedApps: [String] = []
    @Published public private(set) var isArmed = false
    @Published public private(set) var statusText: String?
    @Published public private(set) var failedAttempts = 0

    // MARK: - Settings (persisted under featureSettingKey)

    private static let kApps = "apps"
    private static let kRelockOnSwitch = "relockOnSwitch"
    private static let kRelockOnSleep = "relockOnSleep"
    private static let kIdleMinutes = "idleMinutes"
    private static let kMaxFailures = "maxFailures"

    var relockOnSwitch: Bool {
        get { defaults.bool(forKey: key(Self.kRelockOnSwitch), default: true) }
        set { defaults.set(newValue, forKey: key(Self.kRelockOnSwitch)); objectWillChange.send() }
    }
    var relockOnSleep: Bool {
        get { defaults.bool(forKey: key(Self.kRelockOnSleep), default: true) }
        set { defaults.set(newValue, forKey: key(Self.kRelockOnSleep)); objectWillChange.send() }
    }
    var idleMinutes: Int {
        get { defaults.integer(forKey: key(Self.kIdleMinutes), default: 0) }
        set { defaults.set(newValue, forKey: key(Self.kIdleMinutes)); objectWillChange.send() }
    }
    var maxFailures: Int {
        get { defaults.integer(forKey: key(Self.kMaxFailures), default: 3) }
        set { defaults.set(newValue, forKey: key(Self.kMaxFailures)); objectWillChange.send() }
    }

    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.appLock.rawValue, key: k)
    }

    // MARK: - Gate state

    /// Last successful authentication. Within the grace window, protected
    /// apps open freely (Sapphire behaves the same way).
    static var lastUnlockAt: Date?
    private static let graceSeconds: TimeInterval = 60
    private var lastProtectedApp: String?
    private var idleTimer: Timer?
    private var lastActivityAt = Date()
    private var isAuthenticating = false
    private var givenUp = false

    // MARK: - Lifecycle

    override init(feature: AppFeature) { super.init(feature: feature) }

    override public func start() throws {
        protectedApps = defaults.stringArray(forKey: key(Self.kApps)) ?? []
        failedAttempts = 0
        givenUp = false
        lastActivityAt = Date()
        isArmed = true
        statusText = nil

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(appActivated(_:)),
                       name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appDeactivated(_:)),
                       name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(sleepWillOccur(_:)),
            name: NSWorkspace.willSleepNotification, object: nil)
        // Screensaver start is a distributed notification, not an NSWorkspace one.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(screenDidSleep(_:)),
            name: NSNotification.Name("com.apple.screensaverDidStart"), object: nil)

        startIdleTimer()
    }

    override public func stop() throws {
        isArmed = false
        let ws = NSWorkspace.shared.notificationCenter
        ws.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        idleTimer?.invalidate(); idleTimer = nil
        Self.lastUnlockAt = nil
        lastProtectedApp = nil
        statusText = nil
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        idleTimer?.invalidate()
    }

    // MARK: - App list management

    func addApp(_ bundleID: String) {
        guard !bundleID.isEmpty, !protectedApps.contains(bundleID) else { return }
        protectedApps.append(bundleID)
        persistApps()
    }

    func removeApp(_ bundleID: String) {
        protectedApps.removeAll { $0 == bundleID }
        persistApps()
    }

    private func persistApps() {
        defaults.set(protectedApps, forKey: key(Self.kApps))
        objectWillChange.send()
    }

    /// Human-readable names for the stored bundle IDs (for the UI).
    func appName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let bundle = Bundle(url: url),
           let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String {
            return name
        }
        return (bundleID as NSString).lastPathComponent
    }

    // MARK: - Locking logic

    private func isProtected(_ bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        return protectedApps.contains(id)
    }

    private func withinGrace() -> Bool {
        guard let t = Self.lastUnlockAt else { return false }
        return Date().timeIntervalSince(t) < Self.graceSeconds
    }

    /// Re-arm the gate (call after sleep / switch-away / idle).
    func lockNow() {
        Self.lastUnlockAt = nil
        failedAttempts = 0
        givenUp = false
        statusText = nil
    }

    @objc private func appActivated(_ note: Notification) {
        guard isArmed else { return }
        lastActivityAt = Date()
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let bundleID = app.bundleIdentifier
        guard isProtected(bundleID) else { return }
        guard !withinGrace() else { return }

        if givenUp {
            statusText = L("applock.gaveUp", "App Lock paused after too many failures. Toggle it off and on to re-arm.")
            return
        }
        lastProtectedApp = bundleID
        authenticateThen { [weak self] success in
            guard let self, success else { return }
            Self.lastUnlockAt = Date()
            self.failedAttempts = 0
            self.statusText = nil
        }
    }

    @objc private func appDeactivated(_ note: Notification) {
        guard isArmed, relockOnSwitch else { return }
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        if isProtected(app.bundleIdentifier) {
            // Leaving a protected app immediately re-locks the gate.
            Self.lastUnlockAt = nil
            lastProtectedApp = nil
        }
    }

    @objc private func sleepWillOccur(_ note: Notification) {
        guard isArmed, relockOnSleep else { return }
        lockNow()
    }

    @objc private func screenDidSleep(_ note: Notification) {
        guard isArmed, relockOnSleep else { return }
        lockNow()
    }

    private func startIdleTimer() {
        idleTimer?.invalidate()
        let minutes = idleMinutes
        guard minutes > 0 else { idleTimer = nil; return }
        idleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            let idle = Date().timeIntervalSince(self.lastActivityAt)
            if idle >= Double(minutes) * 60 { self.lockNow() }
        }
    }

    func applySettings() { startIdleTimer() }

    // MARK: - Authentication

    private func authenticateThen(_ completion: @escaping (Bool) -> Void) {
        guard !isAuthenticating else { completion(false); return }
        isAuthenticating = true

        let context = LAContext()
        context.localizedReason = L("applock.reason", "Unlock the protected app")
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No Touch ID / passcode configured — fail closed but explain.
            isAuthenticating = false
            statusText = L("applock.noBiometrics", "No Touch ID or login password is configured on this Mac.")
            completion(false)
            return
        }

        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: context.localizedReason) {
            [weak self] success, _ in
            DispatchQueue.main.async {
                guard let self else { completion(success); return }
                self.isAuthenticating = false
                if !success {
                    self.failedAttempts += 1
                    if self.failedAttempts >= self.maxFailures {
                        self.givenUp = true
                        self.statusText = L("applock.tooMany", "Too many failed attempts. App Lock paused.")
                    } else {
                        self.statusText = L("applock.denied", "Authentication failed. The app was hidden.")
                    }
                    // Hide the protected app that just activated.
                    if let id = self.lastProtectedApp,
                       let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == id }) {
                        app.hide()
                    }
                }
                completion(success)
            }
        }
    }
}

// MARK: - UserDefaults typed helpers

private extension UserDefaults {
    func bool(forKey key: String, default defaultValue: Bool) -> Bool {
        if object(forKey: key) == nil { return defaultValue }
        return bool(forKey: key)
    }
    func integer(forKey key: String, default defaultValue: Int) -> Int {
        if object(forKey: key) == nil { return defaultValue }
        return integer(forKey: key)
    }
}
