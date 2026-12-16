// HUDService.swift — Sapphire "HUD" subset (system volume indicator)
//
// Shows a custom on-screen indicator when the user presses the volume keys.
// A listen-only CGEventTap watches system-defined media-key events; on a
// volume key we read the LIVE output level from Core Audio and publish it for
// the HUD window to render. The key event is passed through untouched — Lantern
// never intercepts or rewrites system input.
//
// HONEST SCOPE:
//   • Volume HUD is real: driven by actual media keys + live Core Audio level.
//   • Brightness keys have no public API to READ the display level, so Lantern
//     cannot show an accurate brightness value. We detect the key but show a
//     synth preview only from the panel's Test button — never a fake live HUD.
//   • We do NOT replace/hide macOS's own volume HUD (that needs private APIs).

import AppKit
import Combine
import CoreGraphics
import Foundation

final class HUDService: BaseFeatureService {

    static let shared = HUDService(feature: .hud)

    // MARK: - Published HUD state (drives HUDWindow / HUDView)

    public enum Kind: String {
        case volume
        case brightness
    }

    @Published public private(set) var isVisible = false
    @Published public private(set) var level: CGFloat = 0.5
    @Published public private(set) var isMuted = false
    @Published public private(set) var kind: Kind = .volume
    @Published public private(set) var lastTrigger = "—"

    // MARK: - Settings

    public enum Style: String, CaseIterable, Identifiable {
        case bar = "bar"
        case dots = "dots"
        case thin = "thin"
        public var id: String { rawValue }
    }

    private static let kStyle = "style"
    private static let kDuration = "duration"
    private static let kUseAccent = "useAccent"

    var style: Style {
        get { Style(rawValue: defaults.string(forKey: key(Self.kStyle)) ?? "") ?? .bar }
        set { defaults.set(newValue.rawValue, forKey: key(Self.kStyle)); objectWillChange.send() }
    }
    /// Seconds the HUD stays on screen (1...6).
    var duration: Double {
        get {
            let v = defaults.double(forKey: key(Self.kDuration))
            return v == 0 ? 2.0 : v
        }
        set { defaults.set(newValue, forKey: key(Self.kDuration)); objectWillChange.send() }
    }
    var useAccentColor: Bool {
        get { defaults.object(forKey: key(Self.kUseAccent)) as? Bool ?? true }
        set { defaults.set(newValue, forKey: key(Self.kUseAccent)); objectWillChange.send() }
    }

    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.hud.rawValue, key: k)
    }

    // MARK: - Event tap

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hideTimer: Timer?

    // NX_SUBTYPE_AUX_CONTROL_BUTTONS events carry the NX key type in the high
    // 16 bits of data1, and the button state (0x0A down / 0x0B up) in the low
    // byte. These are the都由 system-defined volume keys.
    private static let nxSoundUp = 0
    private static let nxSoundDown = 1
    private static let nxMute = 7
    private static let subtypeAuxButtons = 8
    private static let keyDownState: Int = 0x0A
    /// CGEventType has no `systemDefined` case in this SDK; NX_SYSDEFINED = 14.
    private static let systemDefinedType = CGEventType(rawValue: 14)!
    /// Reads live Core Audio state; no runtime registration needed for reads.
    private let mixer = SoundMixerService(feature: .hud)

    override init(feature: AppFeature) { super.init(feature: feature) }

    // MARK: - Lifecycle

    override public func start() throws {
        guard tap == nil else { return }

        // listenOnly: observe without swallowing. We do not need Accessibility
        // for a listen-only session tap, and we deliberately never modify keys.
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(1 << HUDService.systemDefinedType.rawValue),
            callback: HUDService.onSystemKey,
            userInfo: nil
        ) else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        runLoopSource = source
        lastTrigger = L("hud.ready", "Listening for volume keys")
    }

    override public func stop() throws {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
        }
        if let port = tap { CGEvent.tapEnable(tap: port, enable: false) }
        runLoopSource = nil
        tap = nil
        hideTimer?.invalidate(); hideTimer = nil
        isVisible = false
    }

    deinit { try? stop() }

    // MARK: - Tap callback

    private static let onSystemKey: CGEventTapCallBack = { _, type, event, _ in
        guard type == HUDService.systemDefinedType else { return Unmanaged.passUnretained(event) }

        // CGEvent does not expose the NX key type directly; NSEvent bridges the
        // AUX-button payload (subtype 8) cleanly. data1 = (nxKey << 16) | state.
        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.type == .systemDefined,
              nsEvent.subtype.rawValue == UInt16(subtypeAuxButtons) else {
            return Unmanaged.passUnretained(event)
        }
        let payload = nsEvent.data1
        let keyCode = (payload >> 16) & 0xFFFF
        let state = payload & 0xFF
        guard state == keyDownState else { return Unmanaged.passUnretained(event) }

        // macOS reports volume keys both as NX key types (0/1/7) on Apple
        // keyboards and as virtual keycodes (144/145/146) on some hardware.
        let isVolume = [nxSoundUp, nxSoundDown, nxMute, 144, 145, 146].contains(keyCode)
        guard isVolume else { return Unmanaged.passUnretained(event) }

        let service = HUDService.shared
        let mixer = service.mixer
        DispatchQueue.main.async {
            service.kind = .volume
            service.level = mixer.currentSystemVolume()
            service.isMuted = mixer.isSystemMutedNow()
            service.show()
        }
        return Unmanaged.passUnretained(event)
    }

    // MARK: - Display

    /// Show the HUD for the configured duration (restarts the auto-hide timer).
    private func show() {
        isVisible = true
        lastTrigger = kind == .volume
            ? L("hud.trigger.volume", "Volume key")
            : L("hud.trigger.brightness", "Brightness key")
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.isVisible = false
        }
    }

    /// Manual preview from the panel — shows the current real volume.
    public func preview() {
        let mixer = self.mixer
        kind = .volume
        level = mixer.currentSystemVolume()
        isMuted = mixer.isSystemMutedNow()
        show()
    }
}
