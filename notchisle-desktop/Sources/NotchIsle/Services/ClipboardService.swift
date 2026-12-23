// ClipboardService.swift — Clipboard history and management

import Foundation
import AppKit

/// Service managing clipboard operations and history
///
/// Observable so the menu panel can render the live history list. The single
/// instance created in AppDelegate.registerServices() is published as
/// `shared` so SwiftUI views can reach it without touching the runtime's
/// private service dictionary.
public final class ClipboardService: BaseFeatureService {

    /// The instance registered with FeatureRuntime — nil until registration.
    public private(set) static var shared: ClipboardService?

    @Published public private(set) var history: [ClipboardItem] = []

    /// 由设置页「剪贴板 → 保留条数」驱动（notchisle_clipboard_max_items）。
    public var maxHistorySize: Int {
        let raw = UserDefaults.standard.integer(forKey: DefaultsKey.clipboardMaxItems.rawValue)
        return (5...200).contains(raw) ? raw : 50
    }

    /// History survives relaunches (JSON in defaults, capped like memory).
    public static let storageKey = "notchisle_clipboard_history"

    private let pasteboard = NSPasteboard.general
    
    // MARK: - Timer-based monitoring
    private var monitorTimer: Timer?
    private var lastContentHash: String?
    
    public override init(feature: AppFeature) {
        super.init(feature: feature)
        Self.shared = self
        restoreHistory()
    }
    
    public override func start() throws {
        // Poll clipboard contents periodically using a Timer
        // (NSPasteboard.changeNotification was removed in newer SDKs)
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { _ in
            self.checkForChanges()
        }
        #if DEBUG
        print("[NotchIsle] ClipboardService: Started monitoring via timer")
        #endif
    }
    
    public override func stop() throws {
        monitorTimer?.invalidate()
        monitorTimer = nil
        #if DEBUG
        print("[NotchIsle] ClipboardService: Stopped")
        #endif
    }
    
    // MARK: - Private helpers
    
    private func checkForChanges() {
        guard let text = pasteboard.string(forType: .string), !text.isEmpty else { return }
        let hash = text.hashValue.description
        guard hash != lastContentHash else { return }
        lastContentHash = hash
        
        let item = ClipboardItem(
            type: .string,
            content: text,
            timestamp: Date()
        )
        history.insert(item, at: 0)
        if history.count > maxHistorySize {
            history.removeLast(history.count - maxHistorySize)
        }
        persistHistory()
        #if DEBUG
        print("[NotchIsle] ClipboardService: New content detected (\(min(text.count, 30)) chars)")
        #endif
    }
    
    private func hashString(_ s: String) -> String {
        return String(s.hashValue)
    }
    
    // MARK: - Public API
    
    /// Copy text to clipboard.
    /// Records the hash so the monitor does not immediately re-capture the
    /// same content as a "new" entry (duplicate rows in the history list).
    public func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        lastContentHash = text.hashValue.description
    }

    /// Re-copy a history entry back to the clipboard (history restore).
    public func copy(_ item: ClipboardItem) {
        copy(item.content)
    }
    
    /// Get current clipboard content
    public func getSelectedText() -> String? {
        pasteboard.string(forType: .string)
    }
    
    /// Get clipboard history (most recent first)
    public func getHistory() -> [ClipboardItem] {
        return history
    }
    
    /// Clear clipboard history
    public func clearHistory() {
        history.removeAll()
        lastContentHash = nil
        persistHistory()
    }

    // MARK: - History persistence

    private func persistHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    /// Load the persisted history back; entries keep their timestamps so the
    /// list reads the same as before the relaunch.
    private func restoreHistory() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let stored = try? JSONDecoder().decode([ClipboardItem].self, from: data) else { return }
        history = Array(stored.prefix(maxHistorySize))
        if history.count != stored.count { persistHistory() }
    }
}

// MARK: - Data Types

public enum ClipboardItemType: String, CaseIterable, Identifiable, Codable {
    case string = "Text"
    case url = "URL"
    case image = "Image"
    case fileURL = "File Path"
    case rtfd = "Rich Text"
    
    public var id: String { rawValue }
    
    public var description: String {
        switch self {
        case .string: return "Plain Text"
        case .url: return "URL Link"
        case .image: return "Image"
        case .fileURL: return "File Path"
        case .rtfd: return "Rich Text"
        }
    }
}

public struct ClipboardItem: Identifiable, Equatable, Hashable, Codable {
    public let id: UUID
    public let type: ClipboardItemType
    public let content: String
    public let timestamp: Date

    public init(type: ClipboardItemType, content: String, timestamp: Date) {
        self.id = UUID()
        self.type = type
        self.content = content
        self.timestamp = timestamp
    }
    
    public static func == (lhs: ClipboardItem, rhs: ClipboardItem) -> Bool {
        lhs.id == rhs.id
    }
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
