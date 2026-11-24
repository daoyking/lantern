// ShellTheme.swift — 设置窗口外壳的设计 token
//
// 尺寸与排版取自 Sapphire 3.6 的 AX 实测（docs/sapphire-shell-survey.md）：
// 窗口 950×949、侧边栏 250、内容起点 x=556 / 宽 650、行标题 ≈15pt、说明 ≈12pt、
// 行距 55/65、右侧控件列右对齐。

import SwiftUI

enum ShellMetrics {
    static let windowSize = CGSize(width: 950, height: 949)
    static let minWindowSize = CGSize(width: 880, height: 720)
    static let sidebarWidth: CGFloat = 250
    static let contentInset: CGFloat = 25
    static let contentWidth: CGFloat = 649
    static let rowTitleSize: CGFloat = 13.5
    static let rowDescSize: CGFloat = 11.5
    static let pageTitleSize: CGFloat = 26
    static let sidebarRowHeight: CGFloat = 34
    static let cardCorner: CGFloat = 14
}

extension Color {
    static let shellBackground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.043, green: 0.043, blue: 0.055, alpha: 1)
            : NSColor(red: 0.965, green: 0.965, blue: 0.973, alpha: 1)
    })
    static let shellSidebar = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.071, green: 0.071, blue: 0.086, alpha: 1)
            : NSColor(red: 0.933, green: 0.933, blue: 0.945, alpha: 1)
    })
    static let shellCard = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.094, green: 0.094, blue: 0.110, alpha: 1)
            : NSColor.white
    })
    static let shellBorder = Color.primary.opacity(0.08)
    static let shellTextSecondary = Color.primary.opacity(0.55)
    static let shellTextTertiary = Color.primary.opacity(0.38)
    static let shellAccent = Color(red: 0.357, green: 0.620, blue: 1.0)       // #5B9EFF
    static let shellAccentAlt = Color(red: 0.749, green: 0.482, blue: 1.0)    // #BF7BFF
}

/// 内容卡片：圆角 + 细描边 + 轻微填充
struct ShellCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ShellMetrics.cardCorner, style: .continuous)
                    .fill(Color.shellCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: ShellMetrics.cardCorner, style: .continuous)
                            .strokeBorder(Color.shellBorder, lineWidth: 1)
                    )
            )
    }
}
