#!/bin/bash
# Installs or updates Audio Snap (macOS 13 or later).
# Usage: curl -fsSL https://raw.githubusercontent.com/macutility/audio-snap/v1.12.2/install.sh | bash
# Options: --no-open   install without launching the app
#
# Everything runs inside main(), called on the last line, so a download that
# is cut off midway runs nothing at all.

main() {
    set -euo pipefail

    # Each release pins its own download and that file's SHA-256, so a
    # replaced or tampered release asset is refused before anything runs.
    local version="1.12.2"
    local sha256="ca7d3c382e616ed25910140b3b64b96973d305eee7eded26a5f29bc1a54c8b0e"
    local url="https://github.com/macutility/audio-snap/releases/download/v${version}/Audio-Snap.zip"
    # The app must also be signed by Audio Snap's own certificate, not just
    # carry an intact signature.
    local requirement='identifier "app.local.bluetoothshortcuts" and certificate leaf = H"0c631be975e741f2f6723b7f8185b1e2fada0ab6"'
    local dest="/Applications"
    local app_name="Audio Snap.app"
    local bundle_id="app.local.bluetoothshortcuts"
    local open_app=1

    local arg
    for arg in "$@"; do
        case "$arg" in
            --no-open) open_app=0 ;;
            *) echo "Unknown option: $arg" >&2; exit 1 ;;
        esac
    done

    if [ "$(uname -s)" != "Darwin" ]; then
        echo "Sorry, Audio Snap only runs on macOS." >&2
        exit 1
    fi
    local macos_major
    macos_major="$(sw_vers -productVersion | cut -d. -f1)"
    if [ "$macos_major" -lt 13 ]; then
        echo "Sorry, Audio Snap needs macOS 13 or later. You have macOS $(sw_vers -productVersion)." >&2
        exit 1
    fi

    # The path is fixed into the trap now, so cleanup still works after
    # main() returns and its local variables are gone.
    local tmp
    tmp="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp'" EXIT

    echo "Downloading Audio Snap $version..."
    if ! curl -fL --progress-bar "$url" -o "$tmp/Audio-Snap.zip"; then
        echo "The download failed. Check your connection and try again. URL: $url" >&2
        exit 1
    fi

    local actual
    actual="$(shasum -a 256 "$tmp/Audio-Snap.zip" | cut -d' ' -f1)"
    if [ "$actual" != "$sha256" ]; then
        echo "The download doesn't match the published checksum, so nothing was installed." >&2
        echo "Expected $sha256, got $actual." >&2
        exit 1
    fi

    ditto -x -k "$tmp/Audio-Snap.zip" "$tmp/extract"
    local new_app="$tmp/extract/$app_name"
    if [ ! -d "$new_app" ]; then
        echo "The download does not contain \"$app_name\". Nothing was installed." >&2
        exit 1
    fi
    if ! codesign --verify --strict -R="$requirement" "$new_app" 2>/dev/null; then
        echo "The app isn't signed by Audio Snap's certificate, so nothing was installed." >&2
        exit 1
    fi

    local target="$dest/$app_name"
    local is_update=0
    [ -d "$target" ] && is_update=1

    # Quit the installed copy if it's running, so its files can be replaced.
    if [ "$is_update" -eq 1 ] && pgrep -fx "$target/Contents/MacOS/AudioSnap" >/dev/null 2>&1; then
        echo "Quitting the running Audio Snap..."
        osascript -e "tell application id \"$bundle_id\" to quit" >/dev/null 2>&1 || true
        local _
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            pgrep -fx "$target/Contents/MacOS/AudioSnap" >/dev/null 2>&1 || break
            sleep 0.5
        done
    fi

    echo "Installing to $target..."
    if [ -w "$dest" ]; then
        rm -rf "$target"
        ditto "$new_app" "$target"
    else
        echo "Administrator rights are needed to write to $dest."
        sudo rm -rf "$target"
        sudo ditto "$new_app" "$target"
    fi

    if [ "$open_app" -eq 1 ]; then
        open "$target"
    fi

    if [ "$is_update" -eq 1 ]; then
        echo "Audio Snap is updated to $version."
        if [ "$open_app" -eq 0 ]; then echo "Open it from Applications or Spotlight."; fi
    else
        echo "Audio Snap is installed. Its panel is open under the headphones icon in your menu bar: click Add Shortcut next to a device and press a key combination."
        if [ "$open_app" -eq 0 ]; then echo "To open it, run: open \"$target\" (or find Audio Snap in Spotlight)."; fi
    fi
}

main "$@"
