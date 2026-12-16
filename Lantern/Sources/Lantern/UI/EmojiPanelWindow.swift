// EmojiPanelWindow.swift — floating, interactive emoji picker panel.
//
// Unlike HUDWindow (display-only, ignores mouse), this panel accepts clicks.
// It uses .nonactivatingPanel so opening it does not steal focus from the app
// the user was typing in; EmojiService captures that app before opening and
// re-activates it right before posting the Unicode key event.

import AppKit
import Combine
import SwiftUI

public final class EmojiPanelWindowController {
    public static let shared = EmojiPanelWindowController()

    private var panel: NSPanel?
    private var hosting: NSHostingView<EmojiPanelView>?
    private var cancellable: AnyCancellable?
    private let service = EmojiService.shared

    private init() {}

    public func start() {
        guard panel == nil else { return }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 440),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true

        let host = NSHostingView(rootView: EmojiPanelView(service: service))
        host.frame = panel.contentLayoutRect
        panel.contentView = host

        self.panel = panel
        self.hosting = host

        cancellable = service.$panelOpen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] open in
                guard let self else { return }
                if open { self.positionAndShow() } else { panel.orderOut(nil) }
            }
    }

    public func stop() {
        cancellable?.cancel(); cancellable = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        hosting = nil
    }

    private func positionAndShow() {
        guard let panel else { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = frame.midX - panel.frame.width / 2
        let y = frame.midY - panel.frame.height / 2
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.orderFrontRegardless()
    }
}


// MARK: - Emoji picker panel view

struct EmojiPanelView: View {
    @ObservedObject var service: EmojiService

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 8)

    private static let toneNames = ["默认", "浅", "中浅", "中", "中深", "深"]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "face.smiling")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.blue)
                Text(L("emoji.panel.title", "Emoji Picker"))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if !AXIsProcessTrusted() {
                    Image(systemName: "exclamationmark.shield")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .help(L("emoji.noAccess", "Accessibility off — will copy to clipboard instead"))
                }
                Button { service.closePanel() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            // Search
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                TextField(L("emoji.search", "Search emoji or :shortcode…"), text: $service.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
            }
            .padding(8)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 14)

            // Category tabs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip(nil, label: L("emoji.cat.all", "全部"), icon: "square.grid.2x2")
                    ForEach(EmojiService.Category.allCases) { cat in
                        categoryChip(cat, label: categoryName(cat), icon: categoryIcon(cat))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }

            Divider().background(Color.white.opacity(0.1))

            // Recents strip (only when browsing, not searching)
            if service.searchText.isEmpty && service.selectedCategory == nil && !service.recentEmoji.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("emoji.recents", "最近使用"))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                    HStack(spacing: 4) {
                        ForEach(service.recentEmoji.prefix(10)) { emoji in
                            Button { service.insert(emoji) } label: {
                                Text(service.glyph(for: emoji))
                                    .font(.system(size: 20))
                            }
                            .buttonStyle(.plain)
                            .help(":" + emoji.shortcode + ":")
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }

            // Emoji grid
            ScrollView {
                let items = service.filteredEmoji
                if items.isEmpty {
                    Text(L("emoji.noMatch", "No emoji match"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(items) { emoji in
                            Button { service.insert(emoji) } label: {
                                Text(service.glyph(for: emoji))
                                    .font(.system(size: 26))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(Color.white.opacity(0.04))
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help(":" + emoji.shortcode + ":  " + emoji.name)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
            }
            .frame(maxHeight: .infinity)

            // Footer: skin tone + status
            Divider().background(Color.white.opacity(0.1))
            HStack(spacing: 8) {
                Text(L("emoji.tone", "肤色"))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
                Picker("", selection: Binding(
                    get: { service.toneIndex },
                    set: { service.setTone($0) }
                )) {
                    ForEach(0..<6, id: \.self) { i in
                        Text(Self.toneNames[i]).tag(i)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 90)
                .controlSize(.small)
                .colorMultiply(.white)
                Spacer()
                if !service.statusText.isEmpty {
                    Text(service.statusText)
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: 380, height: 440)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.88))
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func categoryChip(_ cat: EmojiService.Category?, label: String, icon: String) -> some View {
        let active = service.selectedCategory == cat
        Button {
            service.selectedCategory = cat
            service.searchText = ""
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10))
                Text(label).font(.system(size: 10, weight: active ? .semibold : .regular))
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .background(active ? Color.blue.opacity(0.3) : Color.white.opacity(0.06))
            .foregroundStyle(active ? .white : .white.opacity(0.7))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func categoryName(_ cat: EmojiService.Category) -> String {
        switch cat {
        case .smileys: return L("emoji.cat.smileys", "笑脸")
        case .people:  return L("emoji.cat.people", "人物")
        case .gestures: return L("emoji.cat.gestures", "手势")
        case .animals: return L("emoji.cat.animals", "动物")
        case .food:    return L("emoji.cat.food", "食物")
        case .symbols: return L("emoji.cat.symbols", "符号")
        }
    }

    private func categoryIcon(_ cat: EmojiService.Category) -> String {
        switch cat {
        case .smileys: return "face.smiling"
        case .people:  return "person.2"
        case .gestures: return "hand.raised"
        case .animals: return "pawprint"
        case .food:    return "fork.knife"
        case .symbols: return "star"
        }
    }
}
