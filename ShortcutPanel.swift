import SwiftUI
import ServiceManagement

struct ShortcutPanelDevice: Identifiable {
    let id: String
    let name: String
    let detail: String
    let isBluetooth: Bool
    let isAvailable: Bool
    let isConnected: Bool
    let isAudioOutput: Bool
    let isConnecting: Bool
    let isRecording: Bool
    let shortcut: String?
    let keycaps: [String]
    let warning: String?
}

struct ShortcutPanel: View {
    let devices: [ShortcutPanelDevice]
    let loadingDevices: Bool
    let bluetoothEnabled: Bool
    let bluetoothAccessDenied: Bool
    let loadingBluetooth: Bool
    let status: String?
    let loginStatus: SMAppService.Status
    let opensInWindow: Bool
    let showsConfirmations: Bool
    let showsSettings: Bool
    let connect: (String) -> Void
    let enableBluetooth: () -> Void
    let startRecording: (String) -> Void
    let cancelRecording: () -> Void
    let remove: (String) -> Void
    let retry: () -> Void
    let toggleLogin: () -> Void
    let togglePresentation: () -> Void
    let toggleConfirmations: () -> Void
    let toggleSettings: () -> Void
    let quit: () -> Void

    init(
        devices: [ShortcutPanelDevice],
        loadingDevices: Bool,
        bluetoothEnabled: Bool,
        bluetoothAccessDenied: Bool,
        loadingBluetooth: Bool,
        status: String?,
        loginStatus: SMAppService.Status,
        opensInWindow: Bool,
        showsConfirmations: Bool,
        showsSettings: Bool,
        connect: @escaping (String) -> Void,
        enableBluetooth: @escaping () -> Void,
        startRecording: @escaping (String) -> Void,
        cancelRecording: @escaping () -> Void,
        remove: @escaping (String) -> Void,
        retry: @escaping () -> Void,
        toggleLogin: @escaping () -> Void,
        togglePresentation: @escaping () -> Void,
        toggleConfirmations: @escaping () -> Void,
        toggleSettings: @escaping () -> Void,
        quit: @escaping () -> Void
    ) {
        self.devices = devices
        self.loadingDevices = loadingDevices
        self.bluetoothEnabled = bluetoothEnabled
        self.bluetoothAccessDenied = bluetoothAccessDenied
        self.loadingBluetooth = loadingBluetooth
        self.status = status
        self.loginStatus = loginStatus
        self.opensInWindow = opensInWindow
        self.showsConfirmations = showsConfirmations
        self.showsSettings = showsSettings
        self.connect = connect
        self.enableBluetooth = enableBluetooth
        self.startRecording = startRecording
        self.cancelRecording = cancelRecording
        self.remove = remove
        self.retry = retry
        self.toggleLogin = toggleLogin
        self.togglePresentation = togglePresentation
        self.toggleConfirmations = toggleConfirmations
        self.toggleSettings = toggleSettings
        self.quit = quit
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hoveredID: String? = nil

    private let panelWidth: CGFloat = 340

    private var accent: Color {
        colorScheme == .dark ? Color(red: 0.71, green: 0.73, blue: 1) : Color(red: 0.23, green: 0.23, blue: 0.64)
    }

    private var panelBacking: Color {
        colorScheme == .dark ? Color(red: 0.09, green: 0.10, blue: 0.16) : Color(red: 0.97, green: 0.97, blue: 0.99)
    }

    private var panelEdge: Color {
        colorScheme == .dark ? Color(red: 0.38, green: 0.42, blue: 0.58) : Color(red: 0.53, green: 0.55, blue: 0.69)
    }

    private var lineColor: Color {
        Color.primary.opacity(contrast == .increased ? 0.34 : 0.17)
    }

    private var panelShape: RoundedRectangle { RoundedRectangle(cornerRadius: panelRadius, style: .continuous) }

    /// In the menu bar panel the window supplies a glass or blurred backdrop, so the content stays clear.
    private var translucentBacking: Bool { !reduceTransparency && !opensInWindow }

    private var isBusy: Bool { devices.contains(where: \.isConnecting) }

    // Concentric geometry: rows sit `inset` inside the panel, so their radius is the panel's minus the inset.
    private let inset: CGFloat = 8
    private var rowRadius: CGFloat { panelRadius - inset }
    private let panelRadius: CGFloat = 19
    private let contentInset: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Group {
                if showsSettings { settingsList } else { deviceList }
            }
            .padding(inset)
            if showsSettings, let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text("Audio Snap \(version)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, contentInset)
                    .padding(.bottom, 12)
            }
            if !showsSettings, let status, !status.isEmpty, status != "Audio Snap" {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, contentInset)
                    .padding(.top, 2)
                    .padding(.bottom, 12)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .frame(width: panelWidth)
        .background { if !translucentBacking { panelShape.fill(panelBacking) } }
        .overlay {
            if !translucentBacking {
                panelShape.strokeBorder(panelEdge.opacity(contrast == .increased ? 1 : 0.55), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(panelShape)
        .tint(accent)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if showsSettings {
                circleButton("chevron.left", size: 12, label: "Back to devices", action: toggleSettings)
            }
            Text(showsSettings ? "Settings" : "Audio Snap")
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !showsSettings {
                circleButton("ellipsis", size: 13, label: "Audio Snap settings", action: toggleSettings)
            }
        }
        .frame(minHeight: 26)
        .padding(.horizontal, contentInset)
        .padding(.top, 10)
    }

    private func circleButton(_ symbol: String, size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 26, height: 26)
                .modifier(GlassBackground(shape: Circle(), interactive: true, fallbackFill: Color.primary.opacity(0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    // MARK: Settings page, built from the same 42 pt rows as the device list.

    private var settingsList: some View {
        VStack(alignment: .leading, spacing: 2) {
            settingRow("window", symbol: "macwindow", title: "Show as Window",
                       detail: "Instead of the menu bar",
                       isOn: opensInWindow, action: togglePresentation)
            if loginStatus == .requiresApproval {
                settingRow("login", symbol: "power", title: "Open at Login",
                           detail: "Approve Audio Snap in Login Items", buttonTitle: "Approve", action: toggleLogin)
            } else {
                settingRow("login", symbol: "power", title: "Open at Login",
                           detail: "Start Audio Snap when you log in",
                           isOn: loginStatus == .enabled, action: toggleLogin)
            }
            settingRow("confirmations", symbol: "checkmark.bubble", title: "Show Confirmations",
                       detail: "A badge after each shortcut",
                       isOn: showsConfirmations, action: toggleConfirmations)
            if devices.contains(where: { $0.warning != nil }) {
                settingRow("retry", symbol: "arrow.clockwise", title: "Retry Shortcuts",
                           detail: "Register shortcuts that failed", action: retry)
            }
            settingRow("quit", symbol: "xmark", title: "Quit Audio Snap", detail: nil, destructive: true, action: quit)
        }
    }

    /// A settings row: a switch when `isOn` is given, a small button when `buttonTitle` is given,
    /// otherwise the whole row is the action. Clicking anywhere on the row does the same as its control.
    private func settingRow(_ id: String, symbol: String, title: String, detail: String?,
                            isOn: Bool? = nil, buttonTitle: String? = nil, destructive: Bool = false,
                            action: @escaping () -> Void) -> some View {
        let rowID = "settings." + id
        let hovered = hoveredID == rowID
        let tint: Color = destructive ? .red : .secondary
        return HStack(spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(destructive ? Color.red.opacity(0.12) : Color.primary.opacity(0.08))
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(destructive ? Color.red : Color.primary)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
            }
            // Only the label area takes row clicks, so a click on the switch or button is never handled twice.
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(isOn.map { $0 ? "On" : "Off" } ?? "")
            .accessibilityAction(.default, action)
            if let isOn {
                Toggle(title, isOn: Binding(get: { isOn }, set: { _ in action() }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            } else if let buttonTitle {
                Button(action: action) {
                    Text(buttonTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 22)
                        .modifier(GlassBackground(shape: Capsule(), interactive: true,
                                                  fallbackFill: Color.primary.opacity(0.06), fallbackStroke: lineColor))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, contentInset - inset)
        .padding(.vertical, 7)
        .frame(minHeight: 42)
        .background(RoundedRectangle(cornerRadius: rowRadius, style: .continuous)
            .fill(hovered ? Color.primary.opacity(0.06) : .clear))
        .onHover { inside in
            if inside { hoveredID = rowID } else if hoveredID == rowID { hoveredID = nil }
        }
    }

    private var deviceList: some View {
        ViewThatFits(in: .vertical) {
            deviceRows.fixedSize(horizontal: false, vertical: true)
            ScrollView { deviceRows }
                .frame(height: 320)
        }
        .frame(maxHeight: 320)
    }

    // The glass container must sit inside ViewThatFits; outside it, SwiftUI drops the glass elements.
    private var deviceRows: some View { glassContainer { rowStack } }

    @ViewBuilder
    private func glassContainer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if #available(macOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: 4, content: content)
        } else {
            content()
        }
    }

    private var rowStack: some View {
        VStack(alignment: .leading, spacing: 2) {
            if devices.isEmpty, loadingDevices {
                note("Looking for audio devices…", loading: true)
            }
            ForEach(devices, content: deviceRow)
            bluetoothFooter
        }
    }

    @ViewBuilder
    private var bluetoothFooter: some View {
        if !bluetoothEnabled {
            footerButton("Explore Bluetooth Devices", action: enableBluetooth)
        } else if bluetoothAccessDenied {
            note("Allow Bluetooth for Audio Snap in System Settings › Privacy & Security › Bluetooth.")
            footerButton("Check Bluetooth Access", action: enableBluetooth)
        } else if loadingBluetooth {
            note("Checking paired devices…", loading: true)
        } else if !devices.contains(where: { $0.isBluetooth && $0.isAvailable }) {
            note("Pair headphones or speakers in System Settings › Bluetooth.")
            footerButton("Refresh Bluetooth Devices", action: enableBluetooth)
        }
    }

    private func note(_ message: String, loading: Bool = false) -> some View {
        HStack(spacing: 8) {
            if loading { ProgressView().controlSize(.small) }
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, contentInset - inset)
        .padding(.vertical, 6)
    }

    private func footerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.link)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, contentInset - inset)
            .padding(.vertical, 6)
    }

    private func deviceStatus(_ device: ShortcutPanelDevice) -> String {
        if device.isConnecting { return device.isBluetooth ? "Connecting…" : "Switching…" }
        if device.isAudioOutput { return "Playing" }
        if !device.isAvailable { return "Unavailable" }
        if device.isBluetooth { return device.isConnected ? "Connected" : "Not connected" }
        return device.detail.isEmpty ? "Ready" : device.detail
    }

    /// Like the system Sound menu: a filled circle marks the device that is playing.
    private func iconWell(_ device: ShortcutPanelDevice) -> some View {
        ZStack {
            Circle().fill(device.isAudioOutput ? accent : Color.primary.opacity(0.08))
            if device.isConnecting {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: deviceSymbol(device.name))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(device.isAudioOutput ? Color.white : Color.secondary)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }

    /// One 42 pt line per device. Clicking the row plays on it (connecting first for Bluetooth);
    /// the chip on the right records its shortcut.
    private func deviceRow(_ device: ShortcutPanelDevice) -> some View {
        let hovered = hoveredID == device.id
        let canAct = device.isAvailable && !device.isAudioOutput && !isBusy
        let shape = RoundedRectangle(cornerRadius: rowRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                HStack(spacing: 10) {
                    iconWell(device)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.name)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(deviceStatus(device))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .opacity(device.isAvailable ? 1 : 0.5)
                .contentShape(Rectangle())
                .onTapGesture { if canAct { connect(device.id) } }
                .help(canAct ? (device.isBluetooth ? "Connect and play on \(device.name)" : "Play on \(device.name)") : device.name)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(canAct ? .isButton : [])
                .accessibilityAddTraits(device.isAudioOutput ? .isSelected : [])
                .accessibilityAction(.default) { if canAct { connect(device.id) } }

                shortcutChip(device, hovered: hovered)
            }
            if let warning = device.warning, !warning.isEmpty {
                Text(warning)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 38)
            }
        }
        .padding(.horizontal, contentInset - inset)
        .padding(.vertical, 7)
        .frame(minHeight: 42)
        .background(shape.fill(device.isRecording ? accent.opacity(0.12) : (hovered && canAct ? Color.primary.opacity(0.06) : .clear)))
        .modifier(PlayingRowGlass(active: device.isAudioOutput, accent: accent, radius: rowRadius))
        .onHover { inside in
            if inside { hoveredID = device.id } else if hoveredID == device.id { hoveredID = nil }
        }
    }

    private func shortcutChip(_ device: ShortcutPanelDevice, hovered: Bool) -> some View {
        let plain = device.keycaps.isEmpty || device.isRecording
        return HStack(spacing: 4) {
            if hovered, device.shortcut != nil, !device.isRecording {
                Button { remove(device.id) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .frame(width: 18, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove shortcut for \(device.name)")
                .help("Remove Shortcut")
            }
            Button {
                if device.isRecording { cancelRecording() } else { startRecording(device.id) }
            } label: {
                Text(chipTitle(device))
                    .font(.system(size: 11, weight: plain ? .medium : .semibold, design: plain ? .default : .rounded))
                    .tracking(plain ? 0 : 1)
                    .foregroundStyle(device.isRecording ? accent : (device.keycaps.isEmpty ? Color.secondary : Color.primary))
                    .padding(.horizontal, 9)
                    .frame(minWidth: 32, minHeight: 22)
                    // An unset chip stays quiet text until its row is hovered.
                    .modifier(GlassBackground(shape: Capsule(), tint: device.isRecording ? accent.opacity(0.3) : nil,
                                              interactive: true, fallbackFill: Color.primary.opacity(plain ? 0 : 0.06),
                                              fallbackStroke: device.isRecording ? accent : lineColor,
                                              enabled: !device.keycaps.isEmpty || device.isRecording || hovered))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(device.isRecording ? "Recording a shortcut for \(device.name)" : "Shortcut for \(device.name)")
            .accessibilityValue(device.shortcut ?? "None")
            .accessibilityHint(device.isRecording ? "Press a key combination, or Escape to cancel." : "Click, then press a key combination.")
            .help(device.isRecording ? "Press a key combination, or Esc to cancel" : "Click, then press a key combination")
        }
    }

    private func chipTitle(_ device: ShortcutPanelDevice) -> String {
        if device.isRecording { return "Type shortcut…" }
        if device.keycaps.isEmpty { return "Add Shortcut" }
        return device.keycaps.joined()
    }

    private func deviceSymbol(_ name: String) -> String {
        if name.localizedCaseInsensitiveContains("airpods pro") { return "airpodspro" }
        if name.localizedCaseInsensitiveContains("airpods") { return "airpods" }
        if name.localizedCaseInsensitiveContains("speaker") { return "speaker.wave.2" }
        return "headphones"
    }
}

/// Liquid Glass on macOS 26 and later; a plain fill and hairline before that or with Reduce Transparency.
private struct GlassBackground<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive = false
    var fallbackFill: Color
    var fallbackStroke: Color? = nil
    var enabled = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if !enabled {
            content
        } else if #available(macOS 26.0, *), !reduceTransparency {
            content.glassEffect(glass, in: shape)
        } else {
            content
                .background(shape.fill(fallbackFill))
                .overlay {
                    if let fallbackStroke { shape.strokeBorder(fallbackStroke, lineWidth: 1) }
                }
        }
    }

    @available(macOS 26.0, *)
    private var glass: Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        return glass.interactive(interactive)
    }
}

/// The device that is playing sits on tinted glass.
private struct PlayingRowGlass: ViewModifier {
    let active: Bool
    let accent: Color
    let radius: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if !active {
            content
        } else if #available(macOS 26.0, *), !reduceTransparency {
            content.glassEffect(.regular.tint(accent.opacity(0.14)), in: shape)
        } else {
            content.background(shape.fill(accent.opacity(0.10)))
        }
    }
}
