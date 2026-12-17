#!/usr/bin/env bash
# Run NotchIsle core logic regression tests without SwiftPM.
# SwiftPM's manifest compiler invokes sandbox-exec internally, which is blocked
# in sandboxed shells — so we compile the Core sources + Tests/main.swift
# directly with swiftc and execute the resulting binary.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

SDK="$(xcrun --sdk macosx --show-sdk-path)"
OUT="${TMPDIR:-/tmp}/notchisle_cli_tests"

echo "[TEST] Compiling core logic test driver…"
xcrun swiftc -target arm64-apple-macosx14.0 -sdk "$SDK" \
    -disable-sandbox \
    -module-cache-path "$(pwd)/.build/mc" \
    -F "$SDK/System/Library/Frameworks" \
    -Xlinker -client_name -Xlinker AppKit \
    -o "$OUT" \
    Sources/NotchIsle/Core/AppFeature.swift \
    Sources/NotchIsle/Core/DefaultsKey.swift \
    Sources/NotchIsle/Core/IslandHoverStateMachine.swift \
    Sources/NotchIsle/Core/Notifications.swift \
    Sources/NotchIsle/Core/FeatureCatalog.swift \
    Sources/NotchIsle/Core/Permissions.swift \
    Sources/NotchIsle/Core/UpdateChecker.swift \
    Sources/NotchIsle/Core/FeatureService.swift \
    Sources/NotchIsle/Core/FeatureRuntime.swift \
    Sources/NotchIsle/Core/StringTable.swift \
    Sources/NotchIsle/Core/PanelLayout.swift \
    Sources/NotchIsle/Core/WindowSnapGeometry.swift \
    Sources/NotchIsle/Services/SystemMetrics.swift \
    Sources/NotchIsle/Services/GPUInfoService.swift \
    Sources/NotchIsle/Services/AppActivityService.swift \
    Sources/NotchIsle/Services/WindowOverviewService.swift \
    Sources/NotchIsle/Services/EnergyMonitorService.swift \
    Sources/NotchIsle/Services/SystemSettingsService.swift \
    Sources/NotchIsle/Services/ScrollInversionService.swift \
    Sources/NotchIsle/Services/DynamicIslandService.swift \
    Sources/NotchIsle/Services/IslandWeatherService.swift \
    Sources/NotchIsle/Services/SportsLiveService.swift \
    Sources/NotchIsle/Services/FinanceWidgetService.swift \
    Sources/NotchIsle/Services/MusicControllerService.swift \
    Sources/NotchIsle/Services/CalendarService.swift \
    Sources/NotchIsle/Services/EyeBreakService.swift \
    Sources/NotchIsle/Services/QuickTimerService.swift \
    Sources/NotchIsle/Services/GeminiLiveService.swift \
    Sources/NotchIsle/Services/GeminiAudioPipe.swift \
    Sources/NotchIsle/Services/NearbyShareService.swift \
    Sources/NotchIsle/Services/LockScreenWidgetsService.swift \
    Sources/NotchIsle/Services/SystemSoundsService.swift \
    Sources/NotchIsle/Services/NotesCaptureService.swift \
    Sources/NotchIsle/Services/FaceIDModels.swift \
    Sources/NotchIsle/Services/FaceIDController.swift \
    Sources/NotchIsle/Services/FaceIDService.swift \
    Sources/NotchIsle/Services/MenuBarHiderService.swift \
    Sources/NotchIsle/UI/FaceIDViews.swift \
    Sources/NotchIsle/Services/GeminiTools.swift \
    Sources/NotchIsle/Services/FocusService.swift \
    Sources/NotchIsle/Services/QuickLaunchService.swift \
    Sources/NotchIsle/Services/FileShelfService.swift \
    Sources/NotchIsle/Services/DownloadMonitorService.swift \
    Sources/NotchIsle/Services/BluetoothRadarService.swift \
    Sources/NotchIsle/Services/ClipboardService.swift \
    Sources/NotchIsle/UI/EyeBreakOverlay.swift \
    Sources/NotchIsle/UI/TimerDoneCard.swift \
    Sources/NotchIsle/UI/NearbyCards.swift \
    Sources/NotchIsle/UI/FocusDoneCard.swift \
    Sources/NotchIsle/UI/DynamicIslandView.swift \
    Tests/main.swift

echo "[TEST] Running…"
"$OUT"
