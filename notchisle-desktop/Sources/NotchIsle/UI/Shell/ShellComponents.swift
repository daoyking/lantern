// ShellComponents.swift — 设置窗口的行/分组/页头组件

import SwiftUI

// MARK: - 页头

struct ShellPageHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: ShellMetrics.pageTitleSize, weight: .semibold))
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.shellTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 8)
    }
}

// MARK: - 分组标题

struct ShellSectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.shellTextSecondary)
            .padding(.top, 10)
            .padding(.bottom, 2)
    }
}

// MARK: - 通用设置行：左标题+说明，右控件

struct ShellRow<Control: View>: View {
    let title: String
    var desc: String?
    var showDivider: Bool = true
    @ViewBuilder var control: Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: ShellMetrics.rowTitleSize, weight: .medium))
                    if let desc, !desc.isEmpty {
                        Text(desc)
                            .font(.system(size: ShellMetrics.rowDescSize))
                            .foregroundStyle(Color.shellTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                control
            }
            .padding(.vertical, 10)

            if showDivider {
                Rectangle().fill(Color.shellBorder).frame(height: 1)
            }
        }
    }
}

// MARK: - 开关行

struct ShellToggleRow: View {
    let title: String
    var desc: String?
    @Binding var isOn: Bool
    var showDivider: Bool = true

    var body: some View {
        ShellRow(title: title, desc: desc, showDivider: showDivider) {
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
    }
}

// MARK: - 分段单选行（对应 Sapphire 的 63/101×24 段控件）

struct ShellSegmentedRow: View {
    let title: String
    var desc: String?
    let options: [String]
    @Binding var selection: Int

    var body: some View {
        ShellRow(title: title, desc: desc) {
            Picker("", selection: $selection) {
                ForEach(options.indices, id: \.self) { i in
                    Text(options[i]).tag(i)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: CGFloat(options.count) * 78)
        }
    }
}

// MARK: - 滑块行

struct ShellSliderRow: View {
    let title: String
    var desc: String?
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.05
    var format: (Double) -> String

    var body: some View {
        ShellRow(title: title, desc: desc) {
            HStack(spacing: 10) {
                Slider(value: $value, in: range, step: step)
                    .frame(width: 220)
                Text(format(value))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Color.shellTextSecondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }
}

// MARK: - 步进行

struct ShellStepperRow: View {
    let title: String
    var desc: String?
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String = ""

    var body: some View {
        ShellRow(title: title, desc: desc) {
            HStack(spacing: 6) {
                Text("\(value)")
                    .font(.system(size: 12).monospacedDigit())
                    .frame(minWidth: 28, alignment: .trailing)
                Stepper("", value: $value, in: range)
                    .labelsHidden()
                    .controlSize(.small)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.shellTextSecondary)
                }
            }
        }
    }
}

// MARK: - 下拉行

struct ShellPickerRow: View {
    let title: String
    var desc: String?
    let options: [String]
    @Binding var selection: String

    var body: some View {
        ShellRow(title: title, desc: desc) {
            Picker("", selection: $selection) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .frame(width: 220)
        }
    }
}

// MARK: - 信息/说明块

struct ShellNote: View {
    var icon: String = "info.circle"
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(Color.shellAccent)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.shellTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.shellAccent.opacity(0.08))
        )
    }
}

// MARK: - 侧边栏行

struct ShellSidebarRow: View {
    let title: String
    let icon: String
    let isSelected: Bool
    var badge: String?

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 18)
                .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.62))
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
            Spacer(minLength: 0)
            if let badge, !badge.isEmpty {
                Text(badge)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.shellTextTertiary)
            }
        }
        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.86))
        .padding(.horizontal, 10)
        .frame(height: ShellMetrics.sidebarRowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected
                      ? AnyShapeStyle(LinearGradient(colors: [Color.shellAccent, Color.shellAccentAlt],
                                                     startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(Color.clear))
        )
        .contentShape(Rectangle())
    }
}

// MARK: - 运行时开关绑定

/// 把设置页开关直接接到 FeatureRuntime，保证权限门槛、服务生命周期与菜单状态一致；
/// 避免 `@AppStorage(featureEnabledKey(...))` 只写 UserDefaults 却不启停服务。
func shellRuntimeBinding(_ feature: AppFeature) -> Binding<Bool> {
    Binding(
        get: { FeatureRuntime.shared.isActive(feature) },
        set: { _ in FeatureRuntime.shared.toggle(feature) }
    )
}

// MARK: - 空状态页

struct ShellPlaceholderPage: View {
    let title: String
    let bodyText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ShellPageHeader(title: title)
            ShellNote(icon: "sparkles", text: bodyText)
            Spacer()
        }
        .frame(maxWidth: ShellMetrics.contentWidth, alignment: .leading)
    }
}
