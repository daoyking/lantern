// DefaultsKey.swift — Type-safe UserDefaults keys

import Foundation

/// Centralized UserDefaults keys for NotchIsle preferences
public enum DefaultsKey: String {
    // MARK: - Onboarding
    case onboarded = "notchisle_onboarded"
    case onboardedStep = "notchisle_onboarded_step"
    
    // MARK: - Appearance
    case panelOpacity = "notchisle_panel_opacity"
    case panelPosition = "notchisle.panel.position"
    case showAnimations = "notchisle_show_animations"
    /// 刘海面板展开动画方式：0=淡入 1=滑动 2=弹跳（见 IslandTransitionStyle）
    case islandTransitionStyle = "notchisle_island_transition_style"
    
    // MARK: - Feature enable states (accessors)
    public static func featureEnabledKey(_ featureRawValue: String) -> String {
        "notchisle_feature_\(featureRawValue)_enabled"
    }
    
    public static func featureSettingKey(_ featureRawValue: String, key: String) -> String {
        "notchisle_feature_\(featureRawValue)_\(key)"
    }
    
    // MARK: - Clipboard
    case clipboardMaxItems = "notchisle_clipboard_max_items"
    case clipboardSyncEnabled = "notchisle_clipboard_sync_enabled"
    
    // MARK: - Monitor
    case monitorRefreshInterval = "notchisle_monitor_refresh_ms"
    
    // MARK: - Mouse/Scroll
    case scrollDirection = "notchisle_scroll_direction"
    
    // MARK: - Dynamic Island
    case islandAnimationEnabled = "notchisle_island_animation_enabled"
    // Hover 交互：停留刘海自动展开；延迟为意图延迟（滑过不误开）。
    case islandHoverExpandEnabled = "notchisle_island_hover_expand_enabled"
    case islandHoverExpandDelay = "notchisle_island_hover_expand_delay"
    /// 锁屏后忽略悬停与点击，避免误触（通用页「行为」区）
    case islandNoExpandWhenLocked = "notchisle_island_no_expand_when_locked"
    case islandShowCPU = "notchisle_island_show_cpu"
    case islandShowBattery = "notchisle_island_show_battery"
    case islandShowVolume = "notchisle_island_show_volume"
    case islandShowTime = "notchisle_island_show_time"
    case islandShowDate = "notchisle_island_show_date"
    case islandShowMemory = "notchisle_island_show_memory"
    case islandShowNetwork = "notchisle_island_show_network"
    case islandShowWeather = "notchisle_island_show_weather"
    case islandShowMusic = "notchisle_island_show_music"
    case islandShowNextEvent = "notchisle_island_show_next_event"
    case islandShowGemini = "notchisle_island_show_gemini"
    case islandShowSports = "notchisle_island_show_sports"
    case islandShowFinance = "notchisle_island_show_finance"

    // MARK: - Circle Search（一圈即搜）
    case circleSearchHotkey = "notchisle.circleSearch.hotkey"

    // MARK: - Sports Live（赛事实况）
    case sportsFollowedTeams = "notchisle.sports.followedTeams"

    // MARK: - Finance Widget（行情小组件）
    case financeWatchlist = "notchisle.finance.watchlist"
    case geminiAPIKey = "notchisle_gemini_api_key"
    case geminiModel = "notchisle_gemini_model"
    case geminiVoiceModel = "notchisle_gemini_voice_model"
    case geminiScreenFrames = "notchisle_gemini_screen_frames"
    
    // MARK: - Panel State
    case panelVisible = "notchisle_panel_visible"
}
