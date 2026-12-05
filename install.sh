#!/bin/bash
# Installs or updates Audio Snap (macOS 13+).
# Usage: curl -fsSL https://raw.githubusercontent.com/AmirSH96/audio-snap/main/install.sh | bash
# Options: --no-open   skip launching the app after install
set -euo pipefail

URL="${AUDIO_SNAP_URL:-https://github.com/AmirSH96/audio-snap/releases/latest/download/Audio-Snap.zip}"
DEST="${AUDIO_SNAP_DEST:-/Applications}"
APP_NAME="Audio Snap.app"
BUNDLE_ID="app.local.bluetoothshortcuts"
OPEN_APP=1

for arg in "$@"; do
    case "$arg" in
        --no-open) OPEN_APP=0 ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

# 1. Platform check: macOS 13 or later.
if [ "$(uname -s)" != "Darwin" ]; then
    echo "Sorry, Audio Snap only runs on macOS." >&2
    exit 1
fi
MACOS_MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [ "$MACOS_MAJOR" -lt 13 ]; then
    echo "Sorry, Audio Snap needs macOS 13 or later. You have macOS $(sw_vers -productVersion)." >&2
    exit 1
fi

# 2. Download into a private temp dir, removed on exit.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading Audio Snap..."
if ! curl -fL --progress-bar "$URL" -o "$TMP/Audio-Snap.zip"; then
    echo "The download failed. Check your connection and try again. URL: $URL" >&2
    exit 1
fi

# 3. Extract and verify the app bundle signature.
ditto -x -k "$TMP/Audio-Snap.zip" "$TMP/extract"
NEW_APP="$TMP/extract/$APP_NAME"
if [ ! -d "$NEW_APP" ]; then
    echo "The download does not contain \"$APP_NAME\". Nothing was installed." >&2
    exit 1
fi
if ! codesign --verify --strict "$NEW_APP" 2>/dev/null; then
    echo "The app's code signature failed verification, so nothing was installed." >&2
    exit 1
fi

TARGET="$DEST/$APP_NAME"
EXE="$TARGET/Contents/MacOS/AudioSnap"
IS_UPDATE=0
[ -d "$TARGET" ] && IS_UPDATE=1

# 4. If the installed copy is running, quit it so the files can be replaced.
if [ "$IS_UPDATE" -eq 1 ] && pgrep -f "$EXE" >/dev/null 2>&1; then
    echo "Quitting the running Audio Snap..."
    osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -f "$EXE" >/dev/null 2>&1 || break
        sleep 0.5
    done
fi

# 5. Install. Use sudo only when the destination is not writable.
echo "Installing to $TARGET..."
if [ -w "$DEST" ]; then
    rm -rf "$TARGET"
    ditto "$NEW_APP" "$TARGET"
else
    echo "Administrator rights are needed to write to $DEST."
    sudo rm -rf "$TARGET"
    sudo ditto "$NEW_APP" "$TARGET"
fi

# 6. Clear the quarantine flag (no-op for curl downloads, harmless otherwise).
xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$TARGET/Contents/Info.plist" 2>/dev/null || echo "unknown")"

# 7. Launch unless asked not to.
if [ "$OPEN_APP" -eq 1 ]; then
    open "$TARGET"
fi

# 8. Final message.
if [ "$IS_UPDATE" -eq 1 ]; then
    echo "Audio Snap is updated to $VERSION."
    if [ "$OPEN_APP" -eq 0 ]; then echo "Open it from $TARGET or Spotlight."; fi
else
    echo "Audio Snap is installed. Its panel is open under the headphones icon in your menu bar: click Add Shortcut next to a device and press a key combination."
    if [ "$OPEN_APP" -eq 0 ]; then echo "To open it, run: open \"$TARGET\" (or find Audio Snap in Spotlight)."; fi
fi
