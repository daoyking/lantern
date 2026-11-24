# 灵屿 NotchIsle (NotchIsle) — macOS 菜单栏 / 灵动岛 Agent

## 概览

灵屿 NotchIsle 是一个 macOS 菜单栏 + 灵动岛工具集，基于 Lantern（vorssaint-utils 的 clean-room 复刻，GPL-3.0）改造而来，新增四大功能：一圈即搜（circleSearch）、赛事实况（sportsLive）、行情小组件（financeWidget）、岛灵桌面智能体（islandAgent）。

- **Bundle ID**: `me.lingyu.notchisle`
- **App 名称**: 灵屿 NotchIsle（英文 NotchIsle）
- **License**: GPL-3.0（见 LICENSE 与 NOTICE）
- **最低 macOS**: 14.0 (Sonoma)
- **依赖**: 零外部依赖（纯 Foundation/AppKit/SwiftUI/ScreenCaptureKit）

## 构建与测试

```bash
bash build.sh all        # 构建 release App + DMG
bash run-tests.sh        # 运行核心逻辑回归测试（Check 计数驱动）
```

已知环境坑：沙箱环境 swiftc 可能报 ModuleCache 无法写入，本项目脚本已把
`-module-cache-path` 指到项目内可写目录 `.build/mc`。

## 架构（沿承 Lantern 四层）

1. **AppFeature** — 全部功能的 enum 目录（String-backed，分组）
2. **FeatureCatalog** — 元数据（权限/硬件/默认开关/优先级/实现级别）
3. **FeatureRuntime** — 注册/启停/toggle 语义（门控、动作、状态型三路）
4. **BaseFeatureService** — 服务基类（start/stop throws + 设置持久化）

新增功能均走同一模式注册进 AppDelegate，UI 挂在灵动岛 7 槽位体系。

## 新增功能

| 功能 | 说明 | 数据源 |
|------|------|--------|
| circleSearch 一圈即搜 | ⌥⇧S 热键 → 圈选屏幕 → 多模态 LLM 识别 → 结果浮窗 | 豆包 vision（回落 Ollama） |
| sportsLive 赛事实况 | 灵动岛比分槽位 + 今日赛程面板，30s 轮询 | TheSportsDB（回落 ESPN） |
| financeWidget 行情小组件 | 自选股现价/涨跌幅 + 走势 sparkline，30s 轮询 | 腾讯行情（Yahoo Chart 辅助） |
| islandAgent 岛灵 | 面板右上角 ✨ → 文本对话；可调用本机工具（计时器/打开应用/媒体键/电量/剪贴板） | 豆包 chat（回落本机 Ollama） |

## 岛灵（桌面智能体）

菜单面板右上角的 ✨ 打开。对话走 OpenAI 兼容接口：豆包
`doubao-seed-2-1-lite-260915` 优先，失败自动回落本机 Ollama
（默认 `qwen2.5:3b`）。工具调用复用 `GeminiToolRegistry` 的 8 个本机能力，
模型不支持 `tools` 参数时会自动去掉工具重试，并从正文 JSON 兜底解析动作。

API Key 解析顺序：环境变量 `ARKCLI_AGENT_PLAN_API_KEY` → 钥匙串
（service `ark-agent-plan`）→ 本机受限文件，绝不写入仓库或日志。

## 语言

StringTable 支持 15 语言，zh-Hans 为主文案，其余回落 en（代码 fallback）。
