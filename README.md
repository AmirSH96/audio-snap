# Audio Snap

Audio Snap is a native macOS app for assigning global keyboard shortcuts to audio devices. It runs locally with Apple frameworks and requires no account, API key, or network service.

![Audio Snap showing playback outputs and paired Bluetooth shortcuts](docs/screenshot.png)

- **Playback Outputs** lists the devices macOS exposes for playback, including built-in speakers, USB, HDMI, connected Bluetooth, and virtual outputs. Use a shortcut or click **Switch Output** to change the default output.
- **Paired Bluetooth** lists paired Bluetooth audio devices. Pair devices in System Settings, then click **Explore Bluetooth Devices** in Audio Snap. Use **Connect Only** to connect a device while leaving routing decisions to macOS and your call app.

Click **Record Shortcut** on a device row, press a key with Control, Option, Shift, or Command, and click **Save**. You can combine modifiers and use punctuation or navigation keys. If macOS rejects a combination, Audio Snap keeps your saved shortcut. Fresh installs start with no shortcuts. Existing Bluetooth shortcuts carry over to **Connect Only**.

Open Audio Snap from the headphones icon in the menu bar, or choose **Show in Window** from its menu. Shortcuts stay active while the app is running.

## Build from source

Install Xcode 26 or later, complete its first-launch setup, and run the build command.

```sh
bash build.sh
```

Open `build/Audio Snap.app`. The script builds for your Mac’s architecture and ad hoc signs the app locally. The deployment target is macOS 13. This release distributes source code.

## Permissions and privacy

Audio Snap asks macOS for Bluetooth access when you first use the Bluetooth feature. The app registers its assigned shortcuts with macOS and reads keystrokes only in the focused shortcut recorder. Device identifiers and shortcut assignments stay in local preferences.

Audio Snap changes the default playback output only when you request it. macOS and your call app manage microphone selection. Connecting a Bluetooth device can trigger macOS’s own routing behavior. [Apple Core Audio documentation](https://developer.apple.com/documentation/coreaudio/core-audio-functions)

## Tests

Run `bash Tests/run.sh` for tests that use synthetic devices. Test real Bluetooth connections and call microphone behavior on a Mac with the intended devices.

[MIT license](LICENSE) · [Private vulnerability reporting](SECURITY.md)
