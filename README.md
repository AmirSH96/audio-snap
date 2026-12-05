<div align="center">

<img src="docs/icon.png" width="112" height="112" alt="Audio Snap app icon">

# Audio Snap

Send your Mac's sound to AirPods, headphones, or speakers with one keyboard shortcut.

[![Release](https://img.shields.io/github/v/release/macutility/audio-snap?style=flat-square&label=release&labelColor=1d1d1f&color=3b3ba3)](https://github.com/macutility/audio-snap/releases/latest)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-3b3ba3?style=flat-square&labelColor=1d1d1f)](#install)
[![Apple silicon and Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-3b3ba3?style=flat-square&labelColor=1d1d1f)](#install)
[![MIT License](https://img.shields.io/badge/license-MIT-3b3ba3?style=flat-square&labelColor=1d1d1f)](LICENSE)

<br>

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/hero.png">
  <img src="docs/hero.gif" width="880" alt="Animated demo: pressing ⌃⌥⌘A connects AirPods Pro and plays on them, then ⌃⌥⌘S switches back to the MacBook speakers. Audio Snap's confirmation badge appears after each change.">
</picture>

<br>

**[Install](#install)** · **[First shortcut](#assign-your-first-shortcut)** · **[Features](#features)** · **[Troubleshooting](#troubleshooting)**

</div>

<br>

## Install

Audio Snap needs macOS 13 Ventura or later. On macOS 26 and later it uses the Liquid Glass look. Paste this into Terminal. It downloads the release into `/Applications`, checks its checksum and signature, and opens the app. Run the latest release's command to update.

```sh
curl -fsSL https://raw.githubusercontent.com/macutility/audio-snap/v1.12.1/install.sh | bash
```

To install without opening the app:

```sh
curl -fsSL https://raw.githubusercontent.com/macutility/audio-snap/v1.12.1/install.sh | bash -s -- --no-open
```

<details>
<summary><b>Download the app instead</b></summary>
<br>

1. Download `Audio-Snap.zip` from the [latest release](https://github.com/macutility/audio-snap/releases/latest).
2. Unzip it and drag **Audio Snap** into **Applications**.
3. Open the app. Apple has not notarized it, because it is signed with the developer's own certificate rather than through Apple's notarization service. macOS therefore blocks the first open from a browser download:
   - **macOS 15 or later:** open **System Settings › Privacy & Security** and click **Open Anyway** for Audio Snap.
   - **macOS 13 or 14:** Control-click Audio Snap in Applications and choose **Open**.

The one-line installer avoids this step, because `curl` downloads are not quarantined.

</details>

<details>
<summary><b>Build from source</b></summary>
<br>

Build with Xcode 26 or later, with its first-launch setup complete.

```sh
git clone https://github.com/macutility/audio-snap.git
cd audio-snap
bash build.sh
```

The app is written to `build/Audio Snap.app`, and the build is universal by default. Move it into Applications:

```sh
mv "build/Audio Snap.app" /Applications/
open "/Applications/Audio Snap.app"
```

The default signature is ad hoc, which changes with every build, so macOS asks for Bluetooth access again after each rebuild. To keep the permission, sign with an identity from your keychain. `security find-identity -v -p codesigning` lists them.

```sh
AUDIO_SNAP_SIGN_IDENTITY="Your Identity Name" bash build.sh
```

For a faster build that targets Apple silicon only, set `AUDIO_SNAP_ARCHS="arm64"`.

> [!TIP]
> If the build stops at the icon step with *A required plugin failed to load*, Xcode's first-launch setup is unfinished. Run `xcodebuild -runFirstLaunch` once, then build again.

</details>

## Assign your first shortcut

1. Click the **headphones icon** in the menu bar. On first launch the panel opens by itself. Find your device in the list. For Bluetooth, pair the device in System Settings, then click **Explore Bluetooth Devices** and allow Bluetooth when macOS asks.
2. Click **Add Shortcut** on the device's row.
3. Press a key together with ⌃, ⌥, ⇧, or ⌘, for example ⌃⌥⌘A. The shortcut saves the moment you press it and works from any app while Audio Snap is running.

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/add-shortcut.png">
  <img src="docs/add-shortcut.gif" width="560" alt="Clicking Add Shortcut next to AirPods Pro and pressing ⌃⌥⌘A.">
</picture>

Shortcut rules:

- A shortcut needs at least one of ⌃, ⌥, ⇧, or ⌘ together with the key. A key pressed alone is refused with the message "Hold ⌃, ⌥, ⇧, or ⌘ while you press a key."
- Press Esc without a modifier to cancel recording.
- Each shortcut belongs to one device. If you pick a combination that another device already uses, Audio Snap says "This shortcut is already assigned to" that device's name.
- If another app already holds the combination, Audio Snap says so and keeps your previous shortcut. Release it in the other app or choose a different one.
- To clear a shortcut, hover over its row and click the **×** on the shortcut.

Click a row, or press its shortcut, to play on that device.

## How it works

Pressing a shortcut runs the action for its row. For a Bluetooth device, Audio Snap connects the device first if it is not already connected, then sets it as the Mac's default playback output. For speakers, displays, and USB outputs, it sets the default output directly. A badge then confirms the result.

```mermaid
flowchart TD
    A["Press a shortcut"] --> B{"Bluetooth device?"}
    B -- "No" --> D["Set default output"]
    B -- "Yes" --> C{"Already connected?"}
    C -- "No" --> E["Connect"]
    C -- "Yes" --> D
    E --> D
    D --> F["Confirmation badge"]
```

Audio Snap uses only Apple frameworks: Carbon for global shortcuts, Core Audio for the output list and switching, IOBluetooth for connections, and ServiceManagement for Open at Login. It changes one system setting, the default playback output, and only when you press a shortcut or click a device. It never changes the microphone, the alert sound device, or any app's own audio settings.

## Features

| | |
| :-- | :-- |
| **Switch any output** | Set a shortcut for built-in speakers, USB, HDMI, DisplayPort, Thunderbolt, AirPlay, or virtual outputs. |
| **Connect Bluetooth** | Connect paired headphones, earbuds, headsets, or speakers, and play on them. |
| **Record any shortcut** | Press the combination you want. Modifiers, punctuation, arrows, function keys, and keypad keys all work. |
| **Menu bar or window** | Use a compact panel in the menu bar, or a regular window with **Show as Window**. |
| **Confirmation badges** | Each action shows a badge: connected, switched, already active, or unavailable. |
| **Open at Login** | Start Audio Snap when you log in. |
| **Universal app** | Runs natively on Apple silicon and Intel Macs. |
| **No keyboard permissions** | Shortcuts use the system hotkey API, so there is no Accessibility or Input Monitoring prompt. Bluetooth access is asked for only when you turn on Bluetooth devices. |

## Settings

Click **•••** in the panel to open settings beside it.

- **Show as Window** switches between the menu bar panel and a regular window. In window mode the menu bar icon is removed.
- **Open at Login** starts Audio Snap when you log in. If macOS needs your approval first, the item reads **Approve Open at Login…** and opens the Login Items settings.
- **Show Confirmations** turns the success badges on or off. Problems such as an unavailable device still show.
- **Retry Shortcuts** appears only when a shortcut failed to register, for example because another app holds it.
- **Quit Audio Snap** quits the app.

## Privacy

Audio Snap makes no network requests and has no analytics. Its global shortcuts fire only for the combinations you assign. It reads keystrokes only while you record a shortcut. It changes only the default playback output, and only when you press a shortcut or click a device.

Bluetooth access is used only to list and connect paired devices, and it is requested only after you turn on Bluetooth devices in the panel. Device identifiers and shortcut assignments are stored in the app's local preferences and never leave your Mac.

## Troubleshooting

<details>
<summary><b>FaceTime or another call app keeps using the Mac's speakers</b></summary>
<br>

Call apps can keep their own audio choice, separate from System Settings. In FaceTime, open the **Video** menu in the menu bar and set Output to **Use System Setting**, or choose your headphones there. See Apple's guide to [choosing audio devices for FaceTime](https://support.apple.com/guide/facetime/fctm26739220/mac). Zoom, Teams, and similar apps have the same kind of setting in their audio preferences.

</details>

<details>
<summary><b>A shortcut doesn't work</b></summary>
<br>

Another app may already hold that combination. Record a different shortcut, or close the other app and click **Retry Shortcuts** in Settings (**•••**).

</details>

<details>
<summary><b>Bluetooth devices don't appear</b></summary>
<br>

Allow Bluetooth for Audio Snap in **System Settings › Privacy & Security › Bluetooth**, then click **Refresh Bluetooth Devices**. Only devices already paired with your Mac are listed.

</details>

<details>
<summary><b>macOS keeps asking for Bluetooth access</b></summary>
<br>

macOS ties the Bluetooth permission to the app's signature. After a rebuild with the default ad hoc signature, or after a switch to a new signing identity, the saved permission no longer matches the app. macOS then asks again, even though System Settings still shows Audio Snap as allowed. Reset the permission once, then choose **Allow** at the next prompt:

```sh
tccutil reset BluetoothAlways app.local.bluetoothshortcuts
```

To keep the permission across future rebuilds, sign with a stable identity, as described in [Build from source](#build-from-source).

</details>

## Uninstall

1. Quit Audio Snap: click **•••**, then **Quit Audio Snap**.
2. Delete **Audio Snap** from Applications.
3. Optionally, remove its saved settings:

   ```sh
   defaults delete app.local.bluetoothshortcuts
   ```

If **Open at Login** is on, turn it off in **•••** before you delete the app, so no login item is left behind.

## Development

```sh
bash Tests/run.sh
```

The tests use synthetic devices. Real Bluetooth connections and call behavior need a Mac with the actual hardware. GitHub Actions builds and tests every push on Apple silicon and Intel runners.

### Project layout

```
audio-snap/
├── Sources/      Swift source for the app
├── Resources/    Info.plist and the app icon
├── Tests/        Unit tests (bash Tests/run.sh)
├── docs/         Images used in this README
├── build.sh      Builds and signs the app
└── install.sh    The one-line installer
```

| Source file | Role |
| :-- | :-- |
| `App.swift` | App lifecycle, menu bar item, shortcut recording and bindings, and actions |
| `ActivityPanel.swift` | The menu bar panel window |
| `AudioOutputs.swift` | Playback device list and default output switching |
| `Bluetooth.swift` | Paired Bluetooth devices and connections |
| `ConnectionFeedback.swift` | On-screen confirmation badge |
| `DeviceBindings.swift` | Saved shortcut assignments |
| `Hotkeys.swift` | Shortcut parsing and global hotkey registration |
| `MainWindow.swift` | Window mode |
| `SettingsCard.swift` | The settings card that opens beside the panel from the ••• button |
| `ShortcutPanel.swift` | The main panel interface |

## License

Audio Snap is released under the [MIT License](LICENSE).

<br>

<div align="center">
<sub>Visuals made with <a href="https://github.com/benjitaylor/skills">Stageshow</a> by Benji Taylor; design checks from <a href="https://github.com/Nutlope/hallmark">Hallmark</a> and <a href="https://impeccable.style">Impeccable</a>. · <a href="SECURITY.md">Report a vulnerability</a></sub>
</div>
