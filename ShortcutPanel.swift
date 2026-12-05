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
    let connect: (String) -> Void
    let enableBluetooth: () -> Void
    let save: (String, String) -> String?
    let shortcutConflict: (String, AudioHotkey) -> String?
    let registerCapture: (UUID, ((AudioHotkey) -> Bool)?) -> Void
    let remove: (String) -> Void
    let retry: () -> Void
    let toggleLogin: () -> Void
    let togglePresentation: () -> Void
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
        connect: @escaping (String) -> Void,
        enableBluetooth: @escaping () -> Void,
        save: @escaping (String, String) -> String?,
        shortcutConflict: @escaping (String, AudioHotkey) -> String?,
        registerCapture: @escaping (UUID, ((AudioHotkey) -> Bool)?) -> Void,
        remove: @escaping (String) -> Void,
        retry: @escaping () -> Void,
        toggleLogin: @escaping () -> Void,
        togglePresentation: @escaping () -> Void,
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
        self.connect = connect
        self.enableBluetooth = enableBluetooth
        self.save = save
        self.shortcutConflict = shortcutConflict
        self.registerCapture = registerCapture
        self.remove = remove
        self.retry = retry
        self.toggleLogin = toggleLogin
        self.togglePresentation = togglePresentation
        self.quit = quit
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private struct Editor {
        var deviceID: String?
        var draft = ""
        var error: String?
        var isRecording = false
    }

    private var editorState = State(wrappedValue: Editor())
    @FocusState private var shortcutFocused: Bool

    private let panelWidth: CGFloat = 404
    private var editing: String? { editorState.wrappedValue.deviceID }

    private var accent: Color {
        colorScheme == .dark ? Color(red: 0.71, green: 0.73, blue: 1) : Color(red: 0.23, green: 0.23, blue: 0.64)
    }

    private var panelBacking: Color {
        colorScheme == .dark ? Color(red: 0.09, green: 0.10, blue: 0.16) : Color(red: 0.95, green: 0.96, blue: 0.99)
    }

    private var rowBacking: Color {
        colorScheme == .dark ? Color(red: 0.15, green: 0.17, blue: 0.24) : .white
    }

    private var panelEdge: Color {
        colorScheme == .dark ? Color(red: 0.38, green: 0.42, blue: 0.58) : Color(red: 0.53, green: 0.55, blue: 0.69)
    }

    private var panelShape: RoundedRectangle { RoundedRectangle(cornerRadius: 19, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 11) {
                deviceList

                if let device = devices.first(where: { $0.id == editing }) {
                    editor(device)
                }

                if let status, !status.isEmpty, status != "Audio Snap" {
                    statusLine(status)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
        }
        .frame(width: panelWidth)
        .background(panelBacking, in: panelShape)
        .overlay { panelShape.strokeBorder(panelEdge, lineWidth: contrast == .increased ? 1.5 : 1).allowsHitTesting(false) }
        .clipShape(panelShape)
        .tint(accent)
    }

    private var headerContent: some View {
        let badgeSize: CGFloat = opensInWindow ? 47 : 36
        return HStack(spacing: opensInWindow ? 13 : 10) {
            Image(systemName: "headphones")
                .font(.system(size: opensInWindow ? 22 : 18, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: badgeSize, height: badgeSize)
                .modifier(ShortcutGlass(cornerRadius: opensInWindow ? 17 : 12, interactive: false))
                .accessibilityHidden(true)

            Text("Audio Snap")
                .font(.system(size: opensInWindow ? 23 : 20, weight: .semibold))
                .tracking(-0.65)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 9)
            settingsMenu
        }
    }

    private var header: some View {
        Group {
            if #available(macOS 26.0, *), !reduceTransparency {
                GlassEffectContainer(spacing: 12) { headerContent }
            } else {
                headerContent
            }
        }
        .padding(.horizontal, opensInWindow ? 17 : 16)
        .padding(.vertical, opensInWindow ? 17 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            if !reduceTransparency {
                ZStack(alignment: .topTrailing) {
                    RadialGradient(
                        colors: [accent.opacity(colorScheme == .dark ? 0.23 : 0.15), accent.opacity(0)],
                        center: .topLeading,
                        startRadius: 8,
                        endRadius: 273
                    )
                    if opensInWindow {
                        ForEach(0..<3) { index in
                            Circle()
                                .strokeBorder(.primary.opacity(contrast == .increased ? 0.14 : 0.075), lineWidth: 1)
                                .frame(width: CGFloat(112 + 34 * index), height: CGFloat(112 + 34 * index))
                                .offset(x: 25 + CGFloat(index) * 15, y: -35 - CGFloat(index) * 10)
                        }
                    }
                }
                .clipped()
                .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottom) { Divider() }
    }

    private var settingsMenu: some View {
        Menu {
            Button(action: togglePresentation) {
                if opensInWindow {
                    Label("Show in Menu Bar", systemImage: "menubar.rectangle")
                } else {
                    Label("Show in Window", systemImage: "macwindow")
                }
            }
            Button(action: toggleLogin) {
                if loginStatus == .enabled {
                    Label("Open at Login", systemImage: "checkmark")
                } else if loginStatus == .requiresApproval {
                    Label("Approve Open at Login…", systemImage: "exclamationmark.circle")
                } else {
                    Text("Open at Login")
                }
            }
            if devices.contains(where: { $0.warning != nil }) {
                Button("Retry Shortcuts", action: retry)
            }
            Divider()
            Button("Quit Audio Snap", action: quit)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 30, height: 30)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Audio Snap settings")
        .help("Settings")
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private var deviceList: some View {
        ViewThatFits(in: .vertical) {
            deviceSections.fixedSize(horizontal: false, vertical: true)
            ScrollView {
                deviceSections
            }
            .frame(height: 288)
        }
        .frame(maxHeight: 288)
    }

    private var deviceSections: some View {
        let outputs = devices.filter { !$0.isBluetooth }
        let paired = devices.filter(\.isBluetooth)
        return VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 6) {
                sectionLabel("Playback Outputs")
                if outputs.isEmpty {
                    if loadingDevices {
                        loadingState("Checking playback outputs…")
                    } else {
                        sectionNote("No playback outputs found.")
                    }
                } else {
                    ForEach(outputs, content: deviceRow)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                sectionLabel("Paired Bluetooth")
                if !bluetoothEnabled {
                    Button("Explore Bluetooth Devices", action: enableBluetooth)
                        .controlSize(.small)
                } else if bluetoothAccessDenied {
                    sectionNote("Allow Bluetooth access in System Settings → Privacy & Security → Bluetooth.")
                    Button("Check Bluetooth Access", action: enableBluetooth)
                        .controlSize(.small)
                } else if loadingBluetooth {
                    loadingState("Checking paired devices…")
                } else if paired.allSatisfy({ !$0.isAvailable }) {
                    sectionNote("Pair headphones or speakers in System Settings → Bluetooth.")
                    Button("Refresh Bluetooth Devices", action: enableBluetooth)
                        .controlSize(.small)
                }
                ForEach(paired, content: deviceRow)
            }
        }
    }

    private func loadingState(_ message: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            sectionNote(message)
        }
    }

    private func sectionNote(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 2)
    }

    private func deviceStatus(_ device: ShortcutPanelDevice) -> String {
        let state: String
        if device.isAudioOutput {
            state = "Current output"
        } else if !device.isAvailable {
            state = "Unavailable"
        } else if device.isBluetooth {
            state = device.isConnected ? "Connected" : "Paired"
        } else {
            state = "Ready"
        }
        return device.detail.isEmpty ? state : "\(device.detail) · \(state)"
    }

    private func deviceRow(_ device: ShortcutPanelDevice) -> some View {
        let isActive = device.isAudioOutput || (device.isBluetooth && device.isAvailable && device.isConnected)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: deviceSymbol(device.name))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isActive ? accent : .secondary)
                    .frame(width: 36, height: 36)
                    .background(
                        (isActive ? accent.opacity(0.09) : Color.primary.opacity(0.045)),
                        in: RoundedRectangle(cornerRadius: 11)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(device.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(device.name)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(isActive ? accent : Color.secondary.opacity(0.7))
                            .frame(width: 5, height: 5)
                            .accessibilityHidden(true)
                        Text(deviceStatus(device))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)
                actionControl(device, isActive: isActive)
            }

            shortcutButton(device)
                .padding(.leading, 45)

            if let warning = device.warning, !warning.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.circle")
                        .accessibilityHidden(true)
                    Text(warning)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 1)
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.leading, 45)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .center) {
            RoundedRectangle(cornerRadius: 16)
                .fill(rowBacking)
                .overlay {
                    if editing == device.id || device.isAudioOutput {
                        RoundedRectangle(cornerRadius: 16).fill(accent.opacity(colorScheme == .dark ? 0.12 : 0.065))
                    }
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(editing == device.id || device.isAudioOutput ? accent.opacity(0.48) : lineColor, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func actionControl(_ device: ShortcutPanelDevice, isActive: Bool) -> some View {
        if device.isConnecting {
            ProgressView().controlSize(.small)
                .accessibilityLabel(device.isBluetooth ? "Connecting to \(device.name)" : "Switching output to \(device.name)")
        } else if isActive {
            Image(systemName: device.isAudioOutput ? "checkmark.circle.fill" : "checkmark.circle")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
        } else if device.isAvailable {
            deviceAction(device)
        }
    }

    @ViewBuilder
    private func deviceAction(_ device: ShortcutPanelDevice) -> some View {
        let button = Button {
            connect(device.id)
        } label: {
            Text(device.isBluetooth ? "Connect Only" : "Switch Output")
                .font(.system(size: 11, weight: .semibold))
        }
        .accessibilityLabel(device.isBluetooth ? "Connect \(device.name) over Bluetooth" : "Switch playback output to \(device.name)")
        .disabled(devices.contains(where: \.isConnecting))
        .controlSize(.small)

        if #available(macOS 26.0, *), !reduceTransparency {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private func shortcutButton(_ device: ShortcutPanelDevice) -> some View {
        Button {
            animate {
                editorState.wrappedValue = Editor(deviceID: device.id, draft: device.shortcut ?? "", isRecording: true)
            }
            shortcutFocused = false
        } label: {
            HStack(spacing: 5) {
                Label("Record Shortcut", systemImage: "keyboard")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(accent)
                Spacer(minLength: 2)
                ForEach(Array(device.keycaps.enumerated()), id: \.offset) { _, key in
                    Text(key)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .frame(minWidth: 22, minHeight: 22)
                        .padding(.horizontal, key.count > 1 ? 3 : 0)
                        .foregroundStyle(.primary)
                        .background(colorScheme == .dark ? Color(red: 0.16, green: 0.18, blue: 0.27) : .white, in: RoundedRectangle(cornerRadius: 6))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(lineColor, lineWidth: 1) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Record shortcut for \(device.name)")
        .accessibilityValue(device.shortcut ?? "Unassigned")
        .help("Record Keyboard Shortcut")
    }

    private func editor(_ device: ShortcutPanelDevice) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Shortcut for \(device.name)")
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                if editorState.wrappedValue.isRecording {
                    ShortcutRecorder(
                        onCapture: { hotkey in
                            editorState.wrappedValue.draft = hotkey.configText
                            editorState.wrappedValue.isRecording = false
                            // A recorded shortcut is saved at once; a conflict keeps the editor open with the error.
                            if let conflict = shortcutConflict(device.id, hotkey) {
                                editorState.wrappedValue.error = conflict
                            } else {
                                commit(device.id)
                            }
                        },
                        onCancel: stopRecording,
                        onError: { editorState.wrappedValue.error = $0 },
                        register: registerCapture
                    )
                    .id(device.id)
                    Button("Type Instead", action: stopRecording)
                        .accessibilityLabel("Type shortcut instead of recording")
                } else {
                    TextField("Option+Shift+P", text: editorState.projectedValue.draft)
                        .font(.system(size: 12, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                        .focused($shortcutFocused)
                        .accessibilityLabel("Keyboard shortcut for \(device.name)")
                        .onSubmit { commit(device.id) }
                        .onChange(of: editorState.wrappedValue.draft) { _ in editorState.wrappedValue.error = nil }
                    Button("Record") {
                        editorState.wrappedValue.error = nil
                        shortcutFocused = false
                        editorState.wrappedValue.isRecording = true
                    }
                    .accessibilityLabel("Record shortcut for \(device.name)")
                }
            }
            .controlSize(.small)

            if let error = editorState.wrappedValue.error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if device.shortcut != nil {
                    Button("Remove", role: .destructive) {
                        remove(device.id)
                        closeEditor()
                    }
                    .buttonStyle(.borderless)
                }
                Spacer()
                Button("Cancel") {
                    if editorState.wrappedValue.isRecording { stopRecording() } else { closeEditor() }
                }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { commit(device.id) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(editorState.wrappedValue.isRecording || editorState.wrappedValue.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(lineColor, lineWidth: 1).allowsHitTesting(false) }
    }

    private func statusLine(_ message: String) -> some View {
        Label(message, systemImage: "waveform")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 3)
            .accessibilityAddTraits(.updatesFrequently)
    }

    private var lineColor: Color {
        Color.primary.opacity(contrast == .increased ? 0.34 : 0.17)
    }

    private func deviceSymbol(_ name: String) -> String {
        if name.localizedCaseInsensitiveContains("airpods pro") { return "airpodspro" }
        if name.localizedCaseInsensitiveContains("airpods") { return "airpods" }
        if name.localizedCaseInsensitiveContains("speaker") { return "speaker.wave.2" }
        return "headphones"
    }

    private func commit(_ id: String) {
        let shortcutDraft = editorState.wrappedValue.draft
        guard !editorState.wrappedValue.isRecording,
              !shortcutDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let result = save(id, shortcutDraft) {
            editorState.wrappedValue.error = result
            shortcutFocused = true
        } else {
            closeEditor()
        }
    }

    private func stopRecording() {
        editorState.wrappedValue.isRecording = false
        editorState.wrappedValue.error = nil
        shortcutFocused = true
    }

    private func closeEditor() {
        shortcutFocused = false
        animate {
            editorState.wrappedValue = Editor()
        }
    }

    private func animate(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .timingCurve(0.22, 0.55, 0.48, 1, duration: 0.24), change)
    }
}

private struct ShortcutGlass: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        if #available(macOS 26.0, *), !reduceTransparency {
            content.glassEffect(.regular.interactive(interactive && !reduceMotion), in: shape)
        } else if reduceTransparency {
            content.background(Color(nsColor: .controlBackgroundColor), in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}
