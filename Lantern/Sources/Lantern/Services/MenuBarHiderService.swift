// MenuBarHiderService.swift — menu-bar icon hider (Hidden Bar parity)
//
// Hiding mechanism:
//  - Default: the classic separator trick — a second NSStatusItem whose
//    length inflates past the widest screen, pushing every icon to its left
//    out of the bar. The user chooses the resting length and cmd-drags icons
//    between the separator and the arrow, so nothing is hidden implicitly.
//  - macOS 27+ native MenuBarClientCore "assessment mode" is intentionally
//    DISABLED for this ad-hoc-signed build. The private API matches bundle IDs
//    only for apps it recognises; on this machine it hid Lantern's own arrow
//    and every third-party icon even when all running bundle IDs were allowed.
//    Keeping the legacy engine is the honest, recoverable behaviour.
//
// Hiding is one assertion/inflation toggle away; feature OFF removes our
// items entirely.

import AppKit

final class MenuBarHiderService: BaseFeatureService {
    static let shared = MenuBarHiderService(feature: .menuBarHider)

    enum EngineKind: String {
        case native      // MenuBarClientCore assertion (macOS 27+)
        case legacy      // separator length inflation (macOS ≤ 26)
        case unavailable // private API gone and legacy is broken → no-op
    }

    @Published private(set) var isCollapsed = false
    @Published var engineKind: EngineKind = .unavailable

    /// Width of the divider between always-visible and collapsible icons.
    /// Backed by DefaultsKey so Settings can change it live. This is the
    /// user-chosen default length; collapse does not depend on an invisible
    /// SF Symbol or on hiding every other app.
    @Published var dividerWidth: CGFloat {
        didSet { applyDividerWidth() }
    }

    /// The toggle arrow owns its own status item. It stays visible in both
    /// engines: native collapse keeps Lantern's own bundle ID in the allow
    /// list, and legacy inflation only grows the separator to its left.
    static let toggleButtonLength = NSStatusItem.squareLength

    /// Native assessment mode is kept behind this gate. It requires a trusted
    /// code signature and a precise AX inventory of status-item owners; this
    /// ad-hoc build has neither, and a live test hid Lantern's own arrow.
    static var nativeEngineEnabled: Bool { false }

    /// Bundle IDs the user explicitly chose to hide on collapse. Empty means
    /// "hide nothing" — collapse never blanket-hides other apps.
    @Published var hiddenBundleIDs: Set<String> {
        didSet { persistHiddenBundleIDs() }
    }

    /// Snapshot of currently running apps that could own a status item.
    /// Refreshed on demand when the settings page appears.
    @Published private(set) var availableApps: [MenuBarApp] = []

    /// One row in the user-facing "which icons to hide" manager.
    struct MenuBarApp: Identifiable, Hashable {
        let bundleID: String
        let name: String
        var id: String { bundleID }
    }

    private var toggleItem: NSStatusItem?
    private var separatorItem: NSStatusItem?
    private var assertion: AnyObject?

    static let dividerWidthKey = DefaultsKey.menuBarDividerWidth.rawValue
    static let hiddenBundleIDsKey = DefaultsKey.menuBarHiddenBundleIDs.rawValue
    static let defaultDividerWidth: CGFloat = 20
    static let dividerWidthRange: ClosedRange<CGFloat> = 6...80

    /// Test hook: true while a native assertion is held.
    static var hasLiveAssertion: Bool { shared.assertion != nil }

    override init(feature: AppFeature) {
        let stored = UserDefaults.standard.object(forKey: Self.dividerWidthKey) as? Double
        let raw = stored.map { CGFloat($0) } ?? Self.defaultDividerWidth
        self.dividerWidth = min(Self.dividerWidthRange.upperBound,
                                max(Self.dividerWidthRange.lowerBound, raw))
        let storedHidden = UserDefaults.standard.array(forKey: Self.hiddenBundleIDsKey) as? [String] ?? []
        self.hiddenBundleIDs = Set(storedHidden)
        super.init(feature: feature)
    }
    deinit {
        if let held = assertion { Self.nativeInvalidate(held) }
    }

    // MARK: - Feature lifecycle

    override func start() throws {
        engineKind = (Self.nativeEngineEnabled && Self.nativeVisibilityAvailable()) ? .native : .legacy
        buildItems()
        isCollapsed = false
        updateToggleButton()
    }

    override func stop() throws {
        expand()
        if let item = separatorItem { NSStatusBar.system.removeStatusItem(item) }
        separatorItem = nil
        if let item = toggleItem { NSStatusBar.system.removeStatusItem(item) }
        toggleItem = nil
        engineKind = .unavailable
    }

    private func buildItems() {
        // Creation order matters: status items flow right→left as they are
        // created, so the arrow is created FIRST (rightmost), the separator
        // second (left of the arrow). The user cmd-drags their own icons
        // between the two; inflating the separator pushes everything left of
        // it out of the bar while the arrow survives at the right edge.
        //
        // macOS 27 returns nil for `arrowtriangle.left.and.arrowtriangle.right`
        // and `chevron.left.and.chevron.right`, which made the arrow a blank
        // status item. Draw a template image ourselves so the control is
        // always visible and still follows the menu bar's light/dark tint.
        let arrow = NSStatusBar.system.statusItem(withLength: Self.toggleButtonLength)
        if let button = arrow.button {
            button.image = Self.toggleImage(collapsed: false)
            button.imagePosition = .imageOnly
            button.isEnabled = true
            button.target = self
            button.action = #selector(toggleClicked)
            button.toolTip = L("menubar.toggle", "收起 / 展开菜单栏图标")
        }
        toggleItem = arrow
        // The divider exists in BOTH engines. Native (macOS 27+) uses it as a
        // visual boundary between pinned and hidden regions; legacy uses it
        // as the inflatable separator that actually pushes icons out. Keeping
        // it in native mode is what makes the width control meaningful there.
        let separator = NSStatusBar.system.statusItem(withLength: dividerWidth)
        separator.button?.isEnabled = false
        separatorItem = separator
    }

    /// Template image for the collapse control. Drawn instead of using an SF
    /// Symbol because macOS 27 may return nil for the chevron-pair symbols,
    /// which left an empty (invisible) status item in the menu bar.
    static func toggleImage(collapsed: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.black.setStroke()

        let path = NSBezierPath()
        path.lineWidth = 1.6
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        // When expanded show « (click hides icons to the left); when collapsed
        // show » (click restores them). The symbol mirrors the current state.
        let pointingLeft = !collapsed
        drawChevron(in: path, x: 2.5, y: size.height / 2, pointingLeft: pointingLeft)
        drawChevron(in: path, x: 9.0, y: size.height / 2, pointingLeft: pointingLeft)
        path.stroke()

        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    private static func drawChevron(in path: NSBezierPath,
                                    x: CGFloat,
                                    y: CGFloat,
                                    pointingLeft: Bool) {
        let radius: CGFloat = 3.6
        if pointingLeft {
            path.move(to: NSPoint(x: x + radius, y: y + radius))
            path.line(to: NSPoint(x: x, y: y))
            path.line(to: NSPoint(x: x + radius, y: y - radius))
        } else {
            path.move(to: NSPoint(x: x, y: y + radius))
            path.line(to: NSPoint(x: x + radius, y: y))
            path.line(to: NSPoint(x: x, y: y - radius))
        }
    }

    private func updateToggleButton(animated: Bool = false) {
        guard let button = toggleItem?.button else { return }
        let image = Self.toggleImage(collapsed: isCollapsed)
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                button.animator().image = image
            }
        } else {
            button.image = image
        }
        button.toolTip = isCollapsed
            ? L("menubar.expand", "展开菜单栏图标")
            : L("menubar.collapse", "收起菜单栏图标")
    }

    /// Push the current divider width to the live status item and persist it.
    private func applyDividerWidth() {
        let clamped = min(Self.dividerWidthRange.upperBound,
                          max(Self.dividerWidthRange.lowerBound, dividerWidth))
        UserDefaults.standard.set(Double(clamped), forKey: Self.dividerWidthKey)
        // While collapsed in legacy mode the separator is inflated to hide
        // icons — don't collapse it back to the resting width mid-hide.
        guard !isCollapsed else { return }
        separatorItem?.length = clamped
    }

    // MARK: - User-managed hide list

    private func persistHiddenBundleIDs() {
        UserDefaults.standard.set(Array(hiddenBundleIDs), forKey: Self.hiddenBundleIDsKey)
    }

    /// Refresh the list of apps the user may choose to hide on collapse.
    /// Includes accessory (menu-bar-only) and regular apps that own a status
    /// item; Lantern itself and system items are excluded.
    func refreshAvailableApps() {
        let own = Bundle.main.bundleIdentifier ?? "me.lantern.menubar"
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> MenuBarApp? in
            guard let bid = app.bundleIdentifier, bid != own else { return nil }
            let name = app.localizedName ?? bid
            return MenuBarApp(bundleID: bid, name: name)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        availableApps = apps
    }

    func isHidden(bundleID: String) -> Bool { hiddenBundleIDs.contains(bundleID) }

    func setHidden(_ bundleID: String, hidden: Bool) {
        if hidden { hiddenBundleIDs.insert(bundleID) }
        else { hiddenBundleIDs.remove(bundleID) }
    }

    /// Bundle IDs allowed to remain visible on collapse: every running app
    /// EXCEPT the ones the user ticked, plus Lantern itself.
    private func allowedBundleIDsForCollapse() -> [String] {
        let own = Bundle.main.bundleIdentifier ?? "me.lantern.menubar"
        let running = availableApps.map(\.bundleID)
        let allowed = running.filter { !hiddenBundleIDs.contains($0) }
        return Array(Set(allowed + [own]))
    }

    @objc private func toggleClicked() { toggle() }

    func toggle() { isCollapsed ? expand() : collapse() }

    // MARK: - Collapse / expand

    func collapse() {
        switch engineKind {
        case .native:
            // User-managed: keep system items (clock, Spotlight, control
            // centre…) and every running app EXCEPT those the user ticked in
            // Settings. When the hide list is empty, nothing is hidden — no
            // blanket collapse. Only the user's explicit choices disappear.
            refreshAvailableApps()
            let allowed = allowedBundleIDsForCollapse()
            Self.nativeActivate(allowedSystemItems: Array(0..<64),
                                allowedBundleIdentifiers: allowed) { [weak self] result in
                guard let self else { return }
                if case .success(let assertion) = result {
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.assertion = assertion
                        self.isCollapsed = true
                        self.updateToggleButton(animated: true)
                    }
                }
            }
        case .legacy:
            // Cover the widest attached display; macOS caps length at 10,000.
            let widest = NSScreen.screens.map { $0.frame.width }.max() ?? 1_728
            separatorItem?.length = max(500, min(widest * 2, 10_000))
            isCollapsed = true
            updateToggleButton(animated: true)
        case .unavailable:
            break
        }
    }

    func expand() {
        if let assertion {
            Self.nativeInvalidate(assertion)
            self.assertion = nil
        }
        let clamped = min(Self.dividerWidthRange.upperBound,
                          max(Self.dividerWidthRange.lowerBound, dividerWidth))
        separatorItem?.length = clamped
        isCollapsed = false
        updateToggleButton(animated: true)
    }

    // MARK: - MenuBarClientCore runtime binding

    // Selectors spelled out exactly; a renamed API fails the availability
    // gate instead of raising mid-call.
    private static let frameworkPath = "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore"
    private static let configurationClass = "MBAssessmentModeConfiguration"
    private static let assertionClass = "MBAssessmentModeAssertion"

    typealias MsgSend4 = @convention(c) (AnyObject, Selector, AnyObject, AnyObject) -> AnyObject
    typealias MsgSend2 = @convention(c) (AnyObject, Selector) -> AnyObject
    typealias MsgSendVoid = @convention(c) (AnyObject, Selector, AnyObject, @escaping (AnyObject?) -> Void) -> Void

    /// True when the framework, both classes and every selector we call
    /// resolve. Read-only — safe to call from tests.
    static func nativeVisibilityAvailable() -> Bool {
        guard dlopen(frameworkPath, RTLD_NOW | RTLD_LOCAL) != nil else { return false }
        guard let configuration = NSClassFromString(configurationClass),
              let assertion = NSClassFromString(assertionClass)
        else { return false }
        let initSel = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
        let activateSel = NSSelectorFromString("activateWithConfiguration:completionHandler:")
        let invalidateSel = NSSelectorFromString("invalidate")
        return configuration.instancesRespond(to: initSel)
            && assertion.instancesRespond(to: activateSel)
            && assertion.instancesRespond(to: invalidateSel)
    }

    private static func msgSend2() -> MsgSend2? {
        guard let sym = dlsym(dlopen(nil, RTLD_NOW), "objc_msgSend") else { return nil }
        return unsafeBitCast(sym, to: MsgSend2.self)
    }

    private static func msgSend4() -> MsgSend4? {
        guard let sym = dlsym(dlopen(nil, RTLD_NOW), "objc_msgSend") else { return nil }
        return unsafeBitCast(sym, to: MsgSend4.self)
    }

    /// Build the assessment-mode configuration via
    /// `initWithAllowedSystemItems:allowedBundleIdentifiers:`.
    /// Both arrays MUST be NSArray (the framework indexes into them).
    static func makeConfiguration(systemItems: [Int], bundleIDs: [String]) -> AnyObject? {
        guard let msgSend = msgSend2(), let msgSend4 = msgSend4(),
              let configuration = NSClassFromString(configurationClass)
        else { return nil }
        let alloc = msgSend(configuration, NSSelectorFromString("alloc"))
        let items = systemItems.map { NSNumber(value: $0) } as NSArray
        let bundles = bundleIDs as NSArray
        return msgSend4(alloc, NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:"), items, bundles)
    }

    /// Activate the assertion. Completion runs on an arbitrary queue with the
    /// opaque assertion handle (keep it; invalidate restores the bar) or nil
    /// on failure.
    static func nativeActivate(allowedSystemItems: [Int],
                               allowedBundleIdentifiers: [String],
                               completion: @escaping (Result<AnyObject, Error>) -> Void) {
        guard let configuration = makeConfiguration(systemItems: allowedSystemItems, bundleIDs: allowedBundleIdentifiers),
              let assertionClass = NSClassFromString(assertionClass),
              let msgSend = msgSend2()
        else {
            completion(.failure(NativeVisibilityError.unavailable))
            return
        }
        let assertion = msgSend(assertionClass, NSSelectorFromString("alloc"))
        let initSel = NSSelectorFromString("init")
        let initFn = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "objc_msgSend"),
                                   to: (@convention(c) (AnyObject, Selector) -> AnyObject).self)
        _ = initFn(assertion, initSel)

        let activateSel = NSSelectorFromString("activateWithConfiguration:completionHandler:")
        let activateFn = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "objc_msgSend"),
                                       to: MsgSendVoid.self)
        activateFn(assertion, activateSel, configuration) { error in
            if error == nil {
                completion(.success(assertion))
            } else {
                completion(.failure(NativeVisibilityError.activation))
            }
        }
    }

    /// Invalidate a held assertion — the bar returns immediately.
    static func nativeInvalidate(_ assertion: AnyObject) {
        guard let msgSend = msgSend2() else { return }
        _ = msgSend(assertion, NSSelectorFromString("invalidate"))
    }

    enum NativeVisibilityError: Error {
        case unavailable
        case activation
    }
}
