<div align="center">

<img src="docs/icon.png" width="128" height="128" alt="Audio Snap icon">

# Audio Snap

**Global keyboard shortcuts for every audio device on your Mac.**

Switch speakers, headphones, and Bluetooth devices with one keystroke, right from the menu bar.

[![Build](https://img.shields.io/github/actions/workflow/status/AmirSH96/audio-snap/build.yml?branch=main&style=flat-square&label=build&labelColor=1E1B4B)](https://github.com/AmirSH96/audio-snap/actions/workflows/build.yml)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-7C6CF2?style=flat-square&logo=apple&logoColor=white&labelColor=1E1B4B)](#requirements)
[![Built with SwiftUI](https://img.shields.io/badge/built_with-SwiftUI-7C6CF2?style=flat-square&logo=swift&logoColor=white&labelColor=1E1B4B)](#project-layout)
[![MIT License](https://img.shields.io/badge/license-MIT-7C6CF2?style=flat-square&labelColor=1E1B4B)](LICENSE)

[Features](#features) · [Install](#install) · [Usage](#usage) · [How it works](#how-it-works) · [Privacy](#privacy) · [Troubleshooting](#troubleshooting)

<br>

<img src="docs/screenshot.png" width="364" alt="The Audio Snap panel: one row per audio device, AirPods highlighted as playing, and shortcut chips on the right">

</div>

<br>

## Features

<table>
<tr>
<td width="33%" valign="top">

### 🔊 Switch outputs

Jump between built-in speakers, USB, HDMI, Bluetooth, and virtual outputs. One shortcut makes a device the Mac's default playback output.

</td>
<td width="33%" valign="top">

### 🎧 Connect Bluetooth

Connect paired earbuds, a headset, or a speaker and send the Mac's sound to it, all without opening System Settings.

</td>
<td width="33%" valign="top">

### ⌨️ Record any shortcut

Press the combination you want and it saves on the spot. Modifiers, punctuation, arrows, and keypad keys all work.

</td>
</tr>
<tr>
<td valign="top">

### 🪶 Stays out of the way

Lives in the menu bar as a compact Liquid Glass panel, or in a regular window if you prefer. Turn on Open at Login and forget about it.

</td>
<td valign="top">

### 🔒 Local by design

No account, no network, no analytics. Device names and shortcuts stay in local preferences.

</td>
<td valign="top">

### ✅ No special permissions

Shortcuts use the system hotkey API, so there is no Accessibility or Input Monitoring prompt. Bluetooth access is requested only when you use it.

</td>
</tr>
</table>

## Install

Audio Snap is distributed as source. Building it takes about a minute.

### Requirements

- macOS 13 Ventura or later, on Apple silicon or Intel
- Xcode 26 or later, with its first-launch setup complete

### Build

```sh
git clone https://github.com/AmirSH96/audio-snap.git
cd audio-snap
bash build.sh
```

The app is written to `build/Audio Snap.app` and ad hoc signed for your Mac. Move it to Applications and open it:

```sh
mv "build/Audio Snap.app" /Applications/
open "/Applications/Audio Snap.app"
```

> [!TIP]
> If the build stops at the icon step with *A required plugin failed to load*, Xcode's first-launch setup is unfinished. Run `xcodebuild -runFirstLaunch` once, then build again.

> [!NOTE]
> macOS remembers permissions such as Bluetooth by the app's signature. The default ad hoc signature changes with every build, so macOS asks again after each rebuild. To keep permissions, sign with a code signing identity from your keychain (`security find-identity -v -p codesigning` lists them):
>
> ```sh
> AUDIO_SNAP_SIGN_IDENTITY="Your Identity Name" bash build.sh
> ```

## Usage

Click the **headphones icon** in the menu bar to open the panel. Each device gets one row, and the one playing now is highlighted.

1. Find the device in the list. For Bluetooth, pair the device in System Settings first, then click **Explore Bluetooth Devices**.
2. Click **Add Shortcut** on its row, or its current shortcut to change it.
3. Press a key together with <kbd>⌃</kbd>, <kbd>⌥</kbd>, <kbd>⇧</kbd>, or <kbd>⌘</kbd>, for example <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>1</kbd>.

That's it: the shortcut saves the moment you press it and works from any app while Audio Snap is running. Press <kbd>Esc</kbd> to cancel. To clear a shortcut, hover over its row and click the **×**. If the combination is already taken, Audio Snap tells you and keeps your previous shortcut.

Click a row, or press its shortcut, to play on that device:

| Device | What happens | Good for |
| :-- | :-- | :-- |
| **Speakers, displays, USB** | Becomes the Mac's default playback output | Sending all sound to speakers, a display, or headphones |
| **Bluetooth** | Connects if needed, then becomes the playback output | Jumping back to earbuds or a headset in one keystroke, even when they are already connected |

A connected Bluetooth device appears once, under the name macOS shows for it.

A small on-screen badge confirms each action: connected, switched, already active, or unavailable. To hide the success badges, click **•••** to open the settings menu beside the panel and turn off **Show Confirmations**. Problems such as an unavailable device still show, so a shortcut never fails silently. Settings also holds **Show as Window**, **Open at Login**, **Retry Shortcuts** when a shortcut failed, and **Quit Audio Snap**.

## How it works

```mermaid
flowchart LR
    K["⌨️ Your shortcut"] --> A["Audio Snap"]
    A -- "Output row" --> C["Core Audio<br/>default output"]
    A -- "Bluetooth row" --> B["IOBluetooth<br/>connection"]
    C --> S["Apps that follow<br/>the system output"]
    B --> C
```

Audio Snap is a small native app built only on Apple frameworks.

| Piece | Apple API |
| :-- | :-- |
| Global shortcuts | Carbon `RegisterEventHotKey` |
| Output list and switching | Core Audio `kAudioHardwarePropertyDefaultOutputDevice` |
| Bluetooth connections | IOBluetooth `openConnection()` |
| Open at Login | ServiceManagement `SMAppService` |

It writes exactly one system setting, the default playback output, and only when you press a shortcut or click a device. It never changes the microphone, the alert sound device, or any app's own audio settings.

## Privacy

Audio Snap makes no network requests. It reads keystrokes only inside its own shortcut recorder, and registers just the shortcuts you assign. Device identifiers and shortcut assignments are stored in the app's local preferences and never leave your Mac.

## Troubleshooting

<details>
<summary><b>FaceTime or another call app keeps using the Mac's speakers</b></summary>
<br>

Call apps can keep their own audio choice, separate from System Settings. In FaceTime, open the **Video** menu in the menu bar and set Output to **Use System Setting**, or pick your headphones there. See Apple's guide to [choosing audio devices for FaceTime](https://support.apple.com/guide/facetime/fctm26739220/mac). Zoom, Teams, and similar apps have the same kind of setting in their audio preferences.

</details>

<details>
<summary><b>A shortcut doesn't work</b></summary>
<br>

Another app may already own that combination. Record a different one, or click **Retry Shortcuts** in Settings (**•••**) after closing the other app.

</details>

<details>
<summary><b>Bluetooth devices don't appear</b></summary>
<br>

Allow Bluetooth for Audio Snap in **System Settings › Privacy & Security › Bluetooth**, then click **Refresh Bluetooth Devices**. Only devices already paired with your Mac are listed.

</details>

<details>
<summary><b>macOS keeps asking for Bluetooth access</b></summary>
<br>

macOS ties the Bluetooth permission to the app's signature. After a rebuild with the default ad hoc signature, or a switch to a new signing identity, the saved permission no longer matches the app, so macOS asks again even though Audio Snap still looks allowed in System Settings. Reset it once, then choose Allow at the next prompt:

```sh
tccutil reset BluetoothAlways app.local.bluetoothshortcuts
```

To keep the permission across future rebuilds, sign with a stable identity as described in [Build](#build).

</details>

## Development

```sh
bash Tests/run.sh
```

The tests use synthetic devices. Real Bluetooth connections and call behavior need a Mac with the actual hardware. GitHub Actions builds and tests every push on Apple silicon and Intel runners.

### Project layout

| File | Role |
| :-- | :-- |
| `App.swift` | App lifecycle, menu bar item, shortcut recording and bindings, and actions |
| `AudioOutputs.swift` | Playback device list and default output switching |
| `Bluetooth.swift` | Paired Bluetooth devices and connections |
| `Hotkeys.swift` | Shortcut parsing and global hotkey registration |
| `DeviceBindings.swift` | Saved shortcut assignments |
| `SettingsCard.swift` | The settings menu that opens beside the panel from the ••• button |
| `ShortcutPanel.swift` | The main panel interface |
| `ActivityPanel.swift` | The menu bar panel window |
| `MainWindow.swift` | Window mode |
| `ConnectionFeedback.swift` | On-screen confirmation badge |

<br>

<div align="center">
<sub>Released under the <a href="LICENSE">MIT License</a> · <a href="SECURITY.md">Report a vulnerability</a></sub>
</div>
