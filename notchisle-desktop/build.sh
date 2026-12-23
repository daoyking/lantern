#!/usr/bin/env bash
# =============================================================================
# NotchIsle Build Script — Direct swiftc Compilation (bypasses SPM ModuleCache bug)
#
# Uses the same approach as vorssaint-utils: direct swiftc + output-file-map.json
# completely avoids SPM manifest compilation which hits the CLT27 ModuleCache
# sandbox restriction (/var/folders/.../C/clang/ModuleCache/).
#
# Commands: clean | build | sign | dmg | notarize | install | run | all
# Usage:    bash build.sh all
# =============================================================================

set -euo pipefail

# Ensure /usr/sbin is in PATH (sandbox strips it)
case ":$PATH:" in
    *":/usr/sbin:"*) ;;
    *) export PATH="$PATH:/usr/sbin" ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")"

readonly APP_NAME="NotchIsle"
readonly BUNDLE_ID="me.lingyu.notchisle"
# 短版本号写在 Resources/Info.plist；build 号取 git 提交数，保证每次打包
# 都有唯一版本（DMG 名与 App 内 CFBundleVersion 同步变化）。
readonly SHORT_VERSION="$({ plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist 2>/dev/null || echo '0.1.0'; })"
readonly BUILD_NUMBER="$({ git rev-list --count HEAD -- . 2>/dev/null || echo 1; })"
readonly VERSION="${SHORT_VERSION}-${BUILD_NUMBER}"
readonly TARGET="arm64-apple-macosx14.0"
readonly SDK="$(xcrun --sdk macosx --show-sdk-path)"

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log_info()   { echo -e "${GREEN}[INFO]${NC} $*"; }
log_warn()   { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error()  { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }
log_step()   { echo -e "${BLUE}[STEP]${NC} $*"; }

# ─── Write output-file-map.json (same shape as vorssaint-utils) ──────────────
write_output_file_map() {
    local out="$1" obj_dir="$2"; shift 2
    {
        printf '{\n  "": {\n    "swift-dependencies": "%s/master.swiftdeps"\n  }\n' "$obj_dir"
        for src in "$@"; do
            local artifact="${src//\//__}"
            artifact="${artifact%.swift}"
            printf ',\n  "%s": {\n    "object": "%s/%s.o",\n    "swift-dependencies": "%s/%s.swiftdeps"\n  }\n' \
                "$src" "$obj_dir" "$artifact" "$obj_dir" "$artifact"
        done
        printf '\n}\n'
    } > "$out"
}

# ─── Clean ─────────────────────────────────────────────────────────────────────
clean() {
    log_step "Cleaning..."
    rm -rf .build build "$APP_NAME.app" "*.dmg"
    log_info "Clean complete."
}

# ─── Build (direct swiftc, no SPM) ─────────────────────────────────────────────
build() {
    local mode="${1:-release}"
    local opt_flags="-O"
    [[ "$mode" == "debug" ]] && opt_flags="-Onone"

    log_step "Building ${APP_NAME} (${mode})..."
    local obj_dir=".build/${mode}/objects"
    mkdir -p "$obj_dir"

    # Collect Swift sources
    local -a SOURCES=(
        Sources/NotchIsle/AppDelegate.swift
        Sources/NotchIsle/NotchIsleApp.swift
        Sources/NotchIsle/Core/AppFeature.swift
        Sources/NotchIsle/Core/DefaultsKey.swift
    Sources/NotchIsle/Core/IslandHoverStateMachine.swift
    Sources/NotchIsle/Core/Notifications.swift
        Sources/NotchIsle/Core/FeatureCatalog.swift
        Sources/NotchIsle/Core/FeatureRuntime.swift
        Sources/NotchIsle/Core/FeatureService.swift
        Sources/NotchIsle/Core/Permissions.swift
        Sources/NotchIsle/Core/UpdateChecker.swift
        Sources/NotchIsle/Core/PanelLayout.swift
        Sources/NotchIsle/Core/StatusItemController.swift
        Sources/NotchIsle/Core/StringTable.swift
        Sources/NotchIsle/Core/WindowSnapGeometry.swift
        Sources/NotchIsle/Services/ClipboardEnhancementService.swift
        Sources/NotchIsle/Services/ClipboardService.swift
        Sources/NotchIsle/Services/DynamicIslandService.swift
        Sources/NotchIsle/Services/IslandWeatherService.swift
        Sources/NotchIsle/Services/MusicControllerService.swift
        Sources/NotchIsle/Services/CalendarService.swift
        Sources/NotchIsle/Services/EyeBreakService.swift
        Sources/NotchIsle/Services/QuickTimerService.swift
        Sources/NotchIsle/Services/GeminiLiveService.swift
        Sources/NotchIsle/Services/GeminiAudioPipe.swift
        Sources/NotchIsle/Services/NearbyShareService.swift
        Sources/NotchIsle/Services/LockScreenWidgetsService.swift
        Sources/NotchIsle/Services/SystemSoundsService.swift
        Sources/NotchIsle/Services/NotesCaptureService.swift
        Sources/NotchIsle/Services/FaceIDModels.swift
        Sources/NotchIsle/Services/FaceIDController.swift
        Sources/NotchIsle/Services/FaceIDService.swift
        Sources/NotchIsle/Services/MenuBarHiderService.swift
        Sources/NotchIsle/Services/GeminiTools.swift
        Sources/NotchIsle/Services/FocusService.swift
        Sources/NotchIsle/Services/QuickLaunchService.swift
        Sources/NotchIsle/Services/FileShelfService.swift
    Sources/NotchIsle/Services/DownloadMonitorService.swift
    Sources/NotchIsle/Services/AppActivityService.swift
    Sources/NotchIsle/Services/MirrorService.swift
    Sources/NotchIsle/Services/WindowOverviewService.swift
    Sources/NotchIsle/Services/GPUInfoService.swift
    Sources/NotchIsle/Services/BluetoothRadarService.swift
        Sources/NotchIsle/Services/VisionRecognition.swift
        Sources/NotchIsle/Services/SportsLiveService.swift
        Sources/NotchIsle/Services/FinanceWidgetService.swift
        Sources/NotchIsle/Services/CircleSearchService.swift
        Sources/NotchIsle/Services/IslandLLM.swift
        Sources/NotchIsle/Services/IslandAgentService.swift
        Sources/NotchIsle/UI/EyeBreakOverlay.swift
        Sources/NotchIsle/UI/TimerDoneCard.swift
        Sources/NotchIsle/UI/NearbyCards.swift
        Sources/NotchIsle/UI/FaceIDViews.swift
    Sources/NotchIsle/UI/FocusDoneCard.swift
        Sources/NotchIsle/Services/EnergyMonitorService.swift
        Sources/NotchIsle/Services/ScrollInversionService.swift
        Sources/NotchIsle/Services/KeepAwakeService.swift
        Sources/NotchIsle/Services/PerAppAudioService.swift
        Sources/NotchIsle/Services/SoundMixerService.swift
        Sources/NotchIsle/Services/SystemMetrics.swift
        Sources/NotchIsle/Services/SystemSettingsService.swift
        Sources/NotchIsle/Services/ToolsServices.swift
        Sources/NotchIsle/Services/WindowManagerService.swift
        Sources/NotchIsle/UI/DynamicIslandView.swift
        Sources/NotchIsle/UI/CircleSearchViews.swift
        Sources/NotchIsle/UI/AgentView.swift
        Sources/NotchIsle/UI/MenuPanelView.swift
        Sources/NotchIsle/UI/OnboardingView.swift
        Sources/NotchIsle/UI/SettingsView.swift
        Sources/NotchIsle/UI/Shell/ShellTheme.swift
        Sources/NotchIsle/UI/Shell/ShellComponents.swift
        Sources/NotchIsle/UI/Shell/SettingsLiveContent.swift
        Sources/NotchIsle/UI/Shell/SettingsP0Content.swift
        Sources/NotchIsle/UI/Shell/SettingsWindowView.swift
        Sources/NotchIsle/UI/Shell/SettingsWindowController.swift
    )

    local file_map="$obj_dir/output-file-map.json"
    write_output_file_map "$file_map" "$obj_dir" "${SOURCES[@]}"

    # Compile — parallel batch mode on all cores (see vorssaint-utils comment:
    # "without -j batches share parsing work across every core, keeping optimisation per-file")
    log_info "Compiling with $(sysctl -n hw.logicalcpu) cores, batch mode…"
    # -disable-sandbox: lets SwiftUI macro plugin server run in sandboxed shells (DSH)
    # -client_name AppKit: SwiftUICore.tbd only allows listed clients (AppKit/SwiftUI/...).
    #   Manual swiftc builds produce the app name which is not on that list, so ld refuses
    #   to link SwiftUICore directly. Pretend to be AppKit to satisfy allowable-clients.
    # -F SDK frameworks: CoreAudioTypes/CoreTransferable are auto-linked and must resolve.
    swiftc "$opt_flags" -incremental -enable-batch-mode \
        -disable-sandbox \
        -module-cache-path "$(pwd)/.build/mc" \
        -j "$(sysctl -n hw.logicalcpu)" \
        -output-file-map "$file_map" \
        -target "$TARGET" -sdk "$SDK" \
        -module-name NotchIsle \
        -F "$SDK/System/Library/Frameworks" \
        -framework SwiftUI \
        -Xlinker -client_name -Xlinker AppKit \
        -Xcc -fPIC \
        "${SOURCES[@]}" \
        -o ".build/${mode}/${APP_NAME}"

    # Copy binary into the .app bundle structure
    local app_path=".build/${mode}/${APP_NAME}.app"
    rm -rf "$app_path"
    mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
    cp ".build/${mode}/${APP_NAME}" "$app_path/Contents/MacOS/${APP_NAME}"
    cp Resources/Info.plist "$app_path/Contents/Info.plist"
    # Fix Info.plist placeholders
    plutil -replace CFBundleExecutable -string "${APP_NAME}" "$app_path/Contents/Info.plist"
    plutil -replace CFBundleIdentifier -string "${BUNDLE_ID}" "$app_path/Contents/Info.plist"
    plutil -replace CFBundleShortVersionString -string "${VERSION%-*}" "$app_path/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "${VERSION#*-}" "$app_path/Contents/Info.plist"
    plutil -replace CFBundleName -string "${APP_NAME}" "$app_path/Contents/Info.plist"
    plutil -replace LSMinimumSystemVersion -string "14.0" "$app_path/Contents/Info.plist"

    # Bundle .lproj resources — without these every L() call falls back to
    # the English literal embedded in Swift source.
    for lproj in Resources/*.lproj; do
        [[ -d "$lproj" ]] || continue
        cp -R "$lproj" "$app_path/Contents/Resources/"
    done

    # Bundle Core ML models for Face ID (Sapphire subset). ArcFace ships as
    # source (.mlpackage) and must be compiled; the liveness model ships
    # pre-compiled (.mlmodelc) and is copied verbatim.
    if [[ -d "Resources/Models/ArcFace.mlpackage" ]]; then
        mkdir -p .build/models
        if [[ ! -d ".build/models/ArcFace.mlmodelc" ]]; then
            xcrun coremlcompiler compile "Resources/Models/ArcFace.mlpackage" .build/models >/dev/null
        fi
        cp -R ".build/models/ArcFace.mlmodelc" "$app_path/Contents/Resources/"
    fi
    if [[ -d "Resources/Models/PassiveLiveness_v4_ANE.mlmodelc" ]]; then
        cp -R "Resources/Models/PassiveLiveness_v4_ANE.mlmodelc" "$app_path/Contents/Resources/"
    fi

    log_info "Binary built at: ${app_path}"
}

# ─── Sign ───────────────────────────────────────────────────────────────────────
sign() {
    local config="${1:-release}"
    local app=".build/${config}/${APP_NAME}.app"
    [[ ! -d "$app" ]] && log_error "App not found. Run 'bash build.sh build' first."

    local identity="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk '/Developer ID|Apple Development/{print $2; exit}')"
    identity="${identity:-\-}"

    log_step "Signing ${app} …"
    cat > "/tmp/${APP_NAME}.entitlements" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key><false/>
    <key>com.apple.security.device.audio-input</key><true/>
    <key>com.apple.security.device.camera</key><true/>
</dict>
</plist>
EOF
    if [[ "$identity" != "-" ]]; then
        codesign --force --sign "$identity" \
            --entitlements "/tmp/${APP_NAME}.entitlements" \
            --options runtime \
            "$app" || log_warn "Code-signing failed (certificate unavailable)"
    else
        # Ad-hoc sign so it still runs
        codesign --force --sign - --options runtime "$app" || true
    fi
    rm -f "/tmp/${APP_NAME}.entitlements"
}

# ─── DMG ───────────────────────────────────────────────────────────────────────
create_dmg() {
    local config="${1:-release}"
    local app=".build/${config}/${APP_NAME}.app"
    [[ ! -d "$app" ]] && log_error "App not found. Run 'bash build.sh build' first."

    local dmg="${APP_NAME}-${VERSION:-unknown}.dmg"
    local staging="$(mktemp -d)"

    log_step "Creating DMG → ${dmg}"
    cp -R "$app" "$staging/${APP_NAME}.app"
    ln -s /Applications "$staging/Applications"

    hdiutil create -volname "${APP_NAME}" \
        -srcfolder "$staging" -ov -format UDZO \
        "$dmg" >/dev/null 2>&1 || \
    hdiutil create -volname "${APP_NAME}" \
        -srcfolder "$staging" -ov -format UDCO \
        "$dmg"

    rm -rf "$staging"
    log_info "DMG created: ${dmg}"
}

# ─── Notarize (requires Apple Developer account + notarytool) ────────────────
notarize() {
    local dmg="${APP_NAME}-${VERSION:-unknown}.dmg"
    [[ -f "$dmg" ]] || log_error "DMG not found. Run 'bash build.sh dmg' first."

    log_step "Notarizing ${dmg}…"
    xcrun notarytool submit "$dmg" \
        --team-id "${TEAM_ID:-}" \
        --apple-id "${APPLE_ID:-}" \
        --password "@env:NOTARY_PASSWORD" \
        --wait || log_warn "Notarization failed or credentials missing"
}

# ─── Install ───────────────────────────────────────────────────────────────────
# Ad-hoc signed apps dragged from a DMG are blocked by Gatekeeper
# ("this Mac can't verify this App"). Installing via this function clears
# quarantine attributes, re-signs, and launches — no manual Finder steps.
install_app() {
    local config="${1:-release}"
    local src=".build/${config}/${APP_NAME}.app"
    local dst="/Applications/${APP_NAME}.app"
    [[ -d "$src" ]] || log_error "App not built yet. Run 'bash build.sh build ${config}' first."

    log_step "Installing ${APP_NAME} → /Applications …"
    # Clear any stale process from a previous copy
    pkill -f "${dst}/Contents/MacOS/${APP_NAME}" 2>/dev/null || true
    rm -rf "$dst"
    cp -R "$src" "$dst"

    # Strip quarantine / Finder metadata that triggers Gatekeeper
    xattr -cr "$dst" 2>/dev/null || true
    # Re-sign ad-hoc so the copied bundle has a valid signature in its new location
    codesign --force --deep --sign - "$dst" 2>/dev/null \
        || log_warn "Re-sign failed (installing anyway)"

    open "$dst"
    log_info "✅ Installed and launched: ${dst}"
    log_info "   If a stale copy in the menu bar remains, it was killed above."
}

# ─── Run ───────────────────────────────────────────────────────────────────────
run_app() {
    local config="${1:-debug}"
    local bin=".build/${config}/${APP_NAME}.app"
    [[ -d "$bin" ]] || log_error "App not built yet. Run 'bash build.sh build ${config}' first."
    open "$bin"
    log_info "Launched ${APP_NAME}."
}

# ─── Main dispatcher ───────────────────────────────────────────────────────────
cmd="${1:-all}"
shift || true

case "$cmd" in
    clean) clean ;;
    build) build "${1:-release}" ;;
    debug) build debug ;;
    release) build release ;;
    sign)  sign "${1:-release}" ;;
    dmg)   create_dmg "${1:-release}" ;;
    notarize) notarize ;;
    install) install_app "${1:-release}" ;;
    run)   run_app "${1:-debug}" ;;
    all)
        clean
        build release
        sign release
        create_dmg release
        log_info "✅ Done! Artefacts:"
        log_info "   App:  .build/release/${APP_NAME}.app"
        ls -lh "${APP_NAME}"*.dmg 2>/dev/null && true
        ;;
    *) log_error "Unknown command: $cmd  (use: clean|build|sign|dmg|notarize|install|run|all)" ;;
esac
