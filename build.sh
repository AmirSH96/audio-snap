#!/bin/bash
set -euo pipefail

source_dir="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$source_dir/build/Audio Snap.app}"
cache="${2:-$source_dir/build/swift-cache}"
icon_name="AudioSnapIcon"
# macOS keys permissions such as Bluetooth to the signature. An ad hoc signature changes with
# every build; set AUDIO_SNAP_SIGN_IDENTITY to a keychain identity to keep them across rebuilds.
sign_identity="${AUDIO_SNAP_SIGN_IDENTITY:--}"
icon="$source_dir/$icon_name.icon"
if [[ ! -d "$icon" ]]; then
    printf '%s\n' "error: required app icon not found: $icon" >&2
    exit 1
fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$cache"
actool="${AUDIO_SNAP_ACTOOL:-$(xcrun --sdk macosx --find actool)}"
"$actool" "$icon" --compile "$app/Contents/Resources" \
    --app-icon "$icon_name" --platform macosx --target-device mac \
    --minimum-deployment-target 13.0 --enable-on-demand-resources NO \
    --output-partial-info-plist "$cache/icon-info.plist" --errors --warnings
test -f "$app/Contents/Resources/Assets.car"
test -f "$app/Contents/Resources/$icon_name.icns"
xcrun --sdk macosx swiftc -O -swift-version 5 \
    -target "$(uname -m)-apple-macos13.0" -module-cache-path "$cache" \
    "$source_dir/ActivityPanel.swift" \
    "$source_dir/App.swift" \
    "$source_dir/AudioOutputs.swift" \
    "$source_dir/Bluetooth.swift" \
    "$source_dir/ConnectionFeedback.swift" \
    "$source_dir/DeviceBindings.swift" \
    "$source_dir/Hotkeys.swift" \
    "$source_dir/MainWindow.swift" \
    "$source_dir/SettingsDrawer.swift" \
    "$source_dir/ShortcutPanel.swift" \
    -o "$app/Contents/MacOS/AudioSnap"
cp "$source_dir/Info.plist" "$app/Contents/Info.plist"
if xattr -p com.apple.FinderInfo "$app" >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo "$app"
fi
codesign --force --sign "$sign_identity" "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
