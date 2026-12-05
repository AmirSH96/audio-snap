#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/audio-snap-tests.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

xcrun --sdk macosx swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
    -module-cache-path "$scratch/modules" \
    "$root/Sources/AudioOutputs.swift" "$root/Sources/DeviceBindings.swift" "$root/Sources/Hotkeys.swift" \
    "$root"/Tests/*.swift -o "$scratch/audio-snap-tests"
"$scratch/audio-snap-tests"
