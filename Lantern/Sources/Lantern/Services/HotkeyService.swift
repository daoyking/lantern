// HotkeyService.swift — Sapphire "keyboardShortcuts" subset
//
// A global hotkey registry: bind a key combination to any of Lantern's
// one-shot actions (volume, media, music, timers, focus…) and it works from
// anywhere on the Mac — no Accessibility permission needed. Carbon's
// RegisterEventHotKey is a public API and is the standard way to do this.
//
// Sapphire's keyboardShortcuts page is a central list of every global hotkey
// with record / clear / conflict detection. This is that, scoped to the
// actions Lantern actually has.
//
// HONEST SCOPE: shortcuts can only trigger actions Lantern owns. They cannot
// replace system shortcuts, and menu-only features without an action binding
// are not listed (there is nothing to fire).

import AppKit
import Carbon.HIToolbox
import Combine
import Foundation

final class HotkeyService: BaseFeatureService {

    static let shared = HotkeyService(feature: .keyboardShortcuts)

    // MARK: - A bindable global action
    public struct Binding: Identifiable, Equatable {
        /// Stable id, also used as the Carbon hotkey id.
        let id: UInt32
        /// Feature whose registered action binding is fired.
        let feature: AppFeature
        /// Display label (localized at render time via labelKey).
        let labelKey: String
        let labelFallback: String
        /// Default hotkey (nil = unbound by default).
        let defaultKeyCode: UInt32?
        let defaultModifiers: UInt32?

        var identifier: String { feature.rawValue }
    }

    /// The actions we expose to global hotkeys. Chosen from features that
    /// already have a real action binding in FeatureRuntime.
    public static let bindableActions: [Binding] = [
        Binding(id: 1, feature: .soundVolumeUp, labelKey: "hotkey.action.volumeUp", labelFallback: "Volume Up",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 2, feature: .soundVolumeDown, labelKey: "hotkey.action.volumeDown", labelFallback: "Volume Down",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 3, feature: .soundMuteToggle, labelKey: "hotkey.action.mute", labelFallback: "Mute / Unmute",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 4, feature: .musicPlayPause, labelKey: "hotkey.action.playPause", labelFallback: "Play / Pause",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 5, feature: .musicNextTrack, labelKey: "hotkey.action.next", labelFallback: "Next Track",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 6, feature: .musicPrevTrack, labelKey: "hotkey.action.prev", labelFallback: "Previous Track",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 7, feature: .timerStart5, labelKey: "hotkey.action.timer5", labelFallback: "5-Minute Timer",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 8, feature: .timerStart10, labelKey: "hotkey.action.timer10", labelFallback: "10-Minute Timer",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 9, feature: .notesCapture, labelKey: "hotkey.action.notes", labelFallback: "Clipboard → Notes",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 10, feature: .launchCalculator, labelKey: "hotkey.action.calculator", labelFallback: "Open Calculator",
                defaultKeyCode: nil, defaultModifiers: nil),
        Binding(id: 11, feature: .launchTerminal, labelKey: "hotkey.action.terminal", labelFallback: "Open Terminal",
                defaultKeyCode: nil, defaultModifiers: nil),
    ]

    // MARK: - Published state
    @Published public private(set) var bindings: [AppFeature: (keyCode: UInt32, modifiers: UInt32)] = [:]
    @Published public private(set) var lastTriggered: String?

    private var registeredHotKeys: [AppFeature: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private static let hotkeySignature: OSType = 0x4C4B4E54  // 'LKNT'

    // MARK: - Settings persistence
    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ action: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.keyboardShortcuts.rawValue, key: "binding." + action)
    }

    private struct Stored: Codable {
        let keyCode: UInt32
        let modifiers: UInt32
    }

    // MARK: - Lifecycle
    override init(feature: AppFeature) { super.init(feature: feature) }

    override public func start() throws {
        loadBindings()
        installHandler()
        registerAll()
    }

    override public func stop() throws {
        unregisterAll()
        if let handler = eventHandler {
            RemoveEventHandler(handler)
            eventHandler = nil
        }
    }

    deinit { try? stop() }

    // MARK: - Load / save
    private func loadBindings() {
        var loaded: [AppFeature: (UInt32, UInt32)] = [:]
        for action in Self.bindableActions {
            if let data = defaults.data(forKey: key(action.identifier)),
               let stored = try? JSONDecoder().decode(Stored.self, from: data) {
                loaded[action.feature] = (stored.keyCode, stored.modifiers)
            } else if let kc = action.defaultKeyCode, let mods = action.defaultModifiers {
                loaded[action.feature] = (kc, mods)
            }
        }
        bindings = loaded
    }

    private func persist(_ binding: Binding, value: (keyCode: UInt32, modifiers: UInt32)?) {
        if let value {
            let stored = Stored(keyCode: value.keyCode, modifiers: value.modifiers)
            defaults.set(try? JSONEncoder().encode(stored), forKey: key(binding.identifier))
        } else {
            defaults.removeObject(forKey: key(binding.identifier))
        }
        objectWillChange.send()
    }

    // MARK: - Carbon handler
    private func installHandler() {
        guard eventHandler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                // Pull the hotkey id out of the Carbon event so we know which
                // action fired; then hand off to the service on the main queue.
                var hotKeyID = EventHotKeyID()
                let result = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if result == noErr {
                    HotkeyService.pendingHotKeyID = hotKeyID.id
                }
                guard let ud = userData else { return noErr }
                let service = Unmanaged<HotkeyService>.fromOpaque(ud).takeUnretainedValue()
                service.handleHotKey()
                return noErr
            },
            1, &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }

    private func handleHotKey() {
        // Carbon gives us only the hotkey id; we map through registered refs.
        // The callback is delivered on the main thread for our app target.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // The fired hotkey is identified by comparing against our registry
            // via the global pending id set by the C callback below.
            let id = Self.pendingHotKeyID
            guard let action = Self.bindableActions.first(where: { $0.id == id }),
                  bindings[action.feature] != nil else { return }
            lastTriggered = L(action.labelKey, action.labelFallback)
            FeatureRuntime.shared.performAction(action.feature)
        }
    }

    private static var pendingHotKeyID: UInt32 = 0

    // MARK: - Registration
    private func registerAll() {
        for action in Self.bindableActions {
            guard let binding = bindings[action.feature] else { continue }
            register(action, keyCode: binding.keyCode, modifiers: binding.modifiers)
        }
    }

    private func register(_ action: Binding, keyCode: UInt32, modifiers: UInt32) {
        let hotKey = EventHotKeyID(signature: Self.hotkeySignature, id: action.id)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode, modifiers, hotKey,
            GetApplicationEventTarget(), 0, &ref
        )
        if status == noErr, let ref { registeredHotKeys[action.feature] = ref }
    }

    private func unregister(_ feature: AppFeature) {
        if let ref = registeredHotKeys.removeValue(forKey: feature) {
            UnregisterEventHotKey(ref)
        }
    }

    private func unregisterAll() {
        for (_, ref) in registeredHotKeys { UnregisterEventHotKey(ref) }
        registeredHotKeys.removeAll()
    }

    // MARK: - Public API (called from UI)
    /// Bind a combination to an action, replacing any prior binding on that
    /// action. Callers should check `isConflicting` first.
    public func setBinding(_ binding: Binding, keyCode: UInt32, modifiers: UInt32) {
        unregister(binding.feature)
        register(binding, keyCode: keyCode, modifiers: modifiers)
        var next = bindings
        next[binding.feature] = (keyCode, modifiers)
        bindings = next
        persist(binding, value: (keyCode, modifiers))
    }

    public func clearBinding(_ binding: Binding) {
        unregister(binding.feature)
        var next = bindings
        next.removeValue(forKey: binding.feature)
        bindings = next
        persist(binding, value: nil)
    }

    /// Actions that already use the same key combination as the candidate.
    public func conflicts(for keyCode: UInt32, modifiers: UInt32, excluding feature: AppFeature) -> [Binding] {
        Self.bindableActions.filter { action in
            guard action.feature != feature,
                  let b = bindings[action.feature] else { return false }
            return b.keyCode == keyCode && b.modifiers == modifiers
        }
    }

    public func binding(for feature: AppFeature) -> (keyCode: UInt32, modifiers: UInt32)? {
        bindings[feature]
    }
}

// MARK: - Key combination formatting

public struct HotkeyCombo {
    /// Human-readable combo, e.g. "⌘⌥K".
    public static func display(keyCode: UInt32, modifiers: UInt32) -> String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        s += keyName(keyCode)
        return s
    }

    /// Convert a Carbon modifier mask into the flag set used by the recorder.
    public static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    public static func keyName(_ keyCode: UInt32) -> String {
        let special: [UInt32: String] = [
            36: "↩", 48: "␣", 49: "␣", 51: "⌫", 53: "⎋", 123: "←", 124: "→",
            125: "↓", 126: "↑", 96: "F5", 97: "F6", 98: "F7", 99: "F8",
            100: "F9", 101: "F10", 109: "F11", 103: "F12"
        ]
        if let s = special[keyCode] { return s }
        guard let c = UCKeyTranslateName(for: keyCode) else { return "key\(keyCode)" }
        return c.uppercased()
    }

    private static func UCKeyTranslateName(for keyCode: UInt32) -> String? {
        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let layout = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
        guard let layout,
              let raw = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = unsafeBitCast(raw, to: CFData.self)
        let keyboardLayout = unsafeBitCast(CFDataGetBytePtr(data), to: UnsafePointer<UCKeyboardLayout>.self)
        let status = UCKeyTranslate(
            keyboardLayout,
            UInt16(keyCode),
            UInt16(kUCKeyActionDown),
            0,
            UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            chars.count,
            &length,
            &chars
        )
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }
}
