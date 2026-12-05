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
    let connect: (String) -> Void
    let enableBluetooth: () -> Void
    let startRecording: (String) -> Void
    let cancelRecording: () -> Void
    let remove: (String) -> Void
    let retry: () -> Void
    let toggleLogin: () -> Void
    let togglePresentation: () -> Void
    let toggleConfirmations: () -> Void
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
        connect: @escaping (String) -> Void,
        enableBluetooth: @escaping () -> Void,
        startRecording: @escaping (String) -> Void,
        cancelRecording: @escaping () -> Void,
        remove: @escaping (String) -> Void,
        retry: @escaping () -> Void,
        toggleLogin: @escaping () -> Void,
        togglePresentation: @escaping () -> Void,
        toggleConfirmations: @escaping () -> Void,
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
        self.connect = connect
        self.enableBluetooth = enableBluetooth
        self.startRecording = startRecording
        self.cancelRecording = cancelRecording
        self.remove = remove
        self.retry = retry
        self.toggleLogin = toggleLogin
        self.togglePresentation = togglePresentation
        self.toggleConfirmations = toggleConfirmations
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

    private var panelShape: RoundedRectangle { RoundedRectangle(cornerRadius: 19, style: .continuous) }

    /// In the menu bar panel the window supplies a glass or blurred backdrop, so the content stays clear.
    private var translucentBacking: Bool { !reduceTransparency && !opensInWindow }

    private var isBusy: Bool { devices.contains(where: \.isConnecting) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            deviceList
                .padding(6)
            if let status, !status.isEmpty, status != "Audio Snap" {
                Divider()
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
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
            Text("Audio Snap")
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            settingsMenu
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var settingsMenu: some View {
        Menu {
            Button(opensInWindow ? "Show in Menu Bar" : "Show in Window", action: togglePresentation)
            // Toggles render as native menu items with a checkmark; a Label's image does not show in a menu.
            if loginStatus == .requiresApproval {
                Button("Approve Open at Login…", action: toggleLogin)
            } else {
                Toggle("Open at Login", isOn: Binding(get: { loginStatus == .enabled }, set: { _ in toggleLogin() }))
            }
            Toggle("Show Confirmations", isOn: Binding(get: { showsConfirmations }, set: { _ in toggleConfirmations() }))
            if devices.contains(where: { $0.warning != nil }) {
                Button("Retry Shortcuts", action: retry)
            }
            Divider()
            Button("Quit Audio Snap", action: quit)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 26, height: 26)
                .modifier(GlassBackground(shape: Circle(), interactive: true, fallbackFill: .clear))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Audio Snap settings")
        .help("Settings")
    }

    private var deviceList: some View {
        ViewThatFits(in: .vertical) {
            deviceRows.fixedSize(horizontal: false, vertical: true)
            ScrollView { deviceRows }
                .frame(height: 320)
        }
        .frame(maxHeight: 320)
    }

    @ViewBuilder
    private var deviceRows: some View {
        if #available(macOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: 6) { rowStack }
        } else {
            rowStack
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
        HStack(spacing: 7) {
            if loading { ProgressView().controlSize(.small) }
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func footerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.link)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
    }

    private func deviceStatus(_ device: ShortcutPanelDevice) -> String {
        if device.isConnecting { return device.isBluetooth ? "Connecting…" : "Switching…" }
        if device.isAudioOutput { return "Playing" }
        if !device.isAvailable { return "Unavailable" }
        if device.isBluetooth { return device.isConnected ? "Connected" : "Not connected" }
        return device.detail.isEmpty ? "Ready" : device.detail
    }

    /// One line per device. Clicking the row plays on it (connecting first for Bluetooth);
    /// the chip on the right records its shortcut.
    private func deviceRow(_ device: ShortcutPanelDevice) -> some View {
        let hovered = hoveredID == device.id
        let canAct = device.isAvailable && !device.isAudioOutput && !isBusy
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                HStack(spacing: 9) {
                    Image(systemName: deviceSymbol(device.name))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(device.isAudioOutput ? accent : .secondary)
                        .frame(width: 22)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.name)
                            .font(.system(size: 13, weight: device.isAudioOutput ? .semibold : .regular))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(deviceStatus(device))
                            .font(.system(size: 11))
                            .foregroundStyle(device.isAudioOutput ? accent : .secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
                .onTapGesture { if canAct { connect(device.id) } }
                .help(canAct ? (device.isBluetooth ? "Connect and play on \(device.name)" : "Play on \(device.name)") : device.name)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(canAct ? .isButton : [])
                .accessibilityAction(.default) { if canAct { connect(device.id) } }

                shortcutChip(device, hovered: hovered)

                Group {
                    if device.isConnecting {
                        ProgressView().controlSize(.small)
                    } else if device.isAudioOutput {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(accent)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: 16)
            }
            if let warning = device.warning, !warning.isEmpty {
                Text(warning)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 31)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(device.isRecording ? accent.opacity(0.12) : (hovered && canAct ? Color.primary.opacity(0.06) : .clear))
        )
        .modifier(PlayingRowGlass(active: device.isAudioOutput, accent: accent))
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
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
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
                    .foregroundStyle(device.isRecording ? accent : (device.keycaps.isEmpty ? Color.secondary : Color.primary))
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .modifier(GlassBackground(shape: Capsule(), tint: device.isRecording ? accent.opacity(0.3) : nil,
                                              interactive: true, fallbackFill: Color.primary.opacity(plain ? 0 : 0.06),
                                              fallbackStroke: device.isRecording ? accent : lineColor))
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

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), !reduceTransparency {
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

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        if !active {
            content
        } else if #available(macOS 26.0, *), !reduceTransparency {
            content.glassEffect(.regular.tint(accent.opacity(0.22)), in: shape)
        } else {
            content.background(shape.fill(accent.opacity(0.10)))
        }
    }
}
