#!/bin/bash
set -euo pipefail

source_dir="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$source_dir/build/Audio Snap.app}"
cache="${2:-$source_dir/build/swift-cache}"
icon_name="AudioSnapIcon"
# macOS keys permissions such as Bluetooth to the signature. An ad hoc signature changes with
# every build; set AUDIO_SNAP_SIGN_IDENTITY to a keychain identity to keep them across rebuilds.
sign_identity="${AUDIO_SNAP_SIGN_IDENTITY:--}"
icon="$source_dir/Resources/$icon_name.icon"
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
# One slice per architecture, joined into a universal binary that runs on Apple silicon and
# Intel Macs. Set AUDIO_SNAP_ARCHS="arm64" for a faster single-architecture build.
read -r -a archs <<< "${AUDIO_SNAP_ARCHS:-arm64 x86_64}"
sources=()
for name in ActivityPanel App AudioOutputs Bluetooth ConnectionFeedback DeviceBindings Hotkeys MainWindow SettingsCard ShortcutPanel; do
    sources+=("$source_dir/Sources/$name.swift")
done
slices=()
for arch in "${archs[@]}"; do
    xcrun --sdk macosx swiftc -O -swift-version 5 \
        -target "$arch-apple-macos13.0" -module-cache-path "$cache/$arch" \
        "${sources[@]}" \
        -o "$cache/AudioSnap-$arch"
    slices+=("$cache/AudioSnap-$arch")
done
lipo -create "${slices[@]}" -output "$app/Contents/MacOS/AudioSnap"
cp "$source_dir/Resources/Info.plist" "$app/Contents/Info.plist"
if xattr -p com.apple.FinderInfo "$app" >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo "$app"
fi
codesign --force --sign "$sign_identity" "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
