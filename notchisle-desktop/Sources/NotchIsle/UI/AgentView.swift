import SwiftUI

// MARK: - 岛灵面板（对话）
//
// 从菜单面板右上角的 ✨ 按钮打开。文本对话 + 工具调用，模型后端
// 豆包优先、本机 Ollama 回落，状态栏显示当前后端与错误。

struct AgentView: View {
    @StateObject private var agent = IslandAgentService.shared
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(PanelSurface.separator)
            transcript
            Divider().overlay(PanelSurface.separator)
            composer
        }
        .frame(width: 420, height: 520)
        .background(.ultraThinMaterial)
        .preferredColorScheme(.dark)
        .onAppear { inputFocused = true }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundStyle(PanelSurface.accent)
            Text(L("agent.title", "岛灵"))
                .font(.headline)
                .foregroundStyle(PanelSurface.title)

            if !agent.providerLabel.isEmpty {
                Text(agent.providerLabel)
                    .font(.caption2)
                    .foregroundStyle(PanelSurface.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
            }

            Spacer()

            Button {
                agent.reset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .foregroundStyle(PanelSurface.secondary)
            }
            .buttonStyle(.plain)
            .help(L("agent.reset", "清空对话"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(PanelSurface.headerBackground)
    }

    // MARK: - 对话区

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if agent.isEmpty {
                        emptyState
                    }
                    ForEach(agent.bubbles) { bubble in
                        bubbleRow(bubble).id(bubble.id)
                    }
                    if agent.isBusy {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(L("agent.thinking", "岛灵正在思考…"))
                                .font(.caption)
                                .foregroundStyle(PanelSurface.tertiary)
                        }
                        .padding(.leading, 4)
                        .id("thinking")
                    }
                }
                .padding(16)
            }
            .onChange(of: agent.bubbles.count) { _, _ in
                withAnimation(.easeOut(duration: 0.18)) {
                    if let last = agent.bubbles.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("agent.emptyTitle", "有什么可以帮你？"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(PanelSurface.title)
            Text(L("agent.emptyHint", "试试：「设一个 5 分钟计时器」「打开 Safari」「现在电量多少」「刚才复制了什么」"))
                .font(.caption)
                .foregroundStyle(PanelSurface.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func bubbleRow(_ bubble: IslandAgentService.Bubble) -> some View {
        if bubble.isTool {
            Text(bubble.text)
                .font(.caption2)
                .foregroundStyle(PanelSurface.tertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .center)
        } else if bubble.isUser {
            Text(bubble.text)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PanelSurface.accent.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            Text(bubble.text)
                .font(.system(size: 13))
                .foregroundStyle(PanelSurface.title)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(PanelSurface.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 输入区

    private var composer: some View {
        HStack(spacing: 8) {
            TextField(L("agent.placeholder", "问岛灵任何事…"), text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...3)
                .focused($inputFocused)
                .onSubmit(submit)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Button(action: submit) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(canSubmit ? PanelSurface.accent : PanelSurface.tertiary)
            }
            .buttonStyle(.plain)
            .disabled(!canSubmit)
            .help(L("agent.send", "发送"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(PanelSurface.footerBackground)
    }

    private var canSubmit: Bool {
        !agent.isBusy && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submit() {
        let text = draft
        draft = ""
        Task { await agent.send(text) }
    }
}
