import AppKit
import Carbon
import CoreBluetooth
import SwiftUI
import os
import ServiceManagement

@main
final class AudioShortcutsApp: NSObject, NSApplicationDelegate, CBCentralManagerDelegate {
    private struct DeviceRow {
        let target: AudioTarget
        let name: String
        var detail: String = ""
        var isAvailable = true
        var isConnected = false
        var isAudioOutput = false
    }

    private let logger = Logger(subsystem: "app.local.bluetoothshortcuts", category: "Application")
    private let defaults = UserDefaults.standard
    private let windowModeKey = "OpensInWindow"
    private let bluetoothEnabledKey = "BluetoothDevicesEnabled"
    private let confirmationsKey = "ShowsConfirmations"
    private var statusItem: NSStatusItem?
    private let activityPanel = ActivityPanel()
    private lazy var connectionFeedback = ConnectionFeedback()
    private lazy var mainWindow = MainWindowPresenter()
    private var registry: AudioHotkeyRegistry?
    private var outputObservation: AudioOutputs.Observation?
    private var recordingID: String?
    private var outputNames: [String: String] = [:]
    private var settingsOpen = false
    private var settingsDismissedAt = Date.distantPast
    private lazy var settingsCard = SettingsCardWindow()
    private var recordingMonitor: Any?
    private var bindings: [DeviceBinding] = []
    private var bindingsReadable = true
    private var registered: Set<AudioHotkey> = []
    private var problems: [String: String] = [:]
    private var pendingTarget: AudioTarget?
    private var message = "Audio Snap"
    private var outputs: [AudioOutputs.Device] = []
    private var bluetoothDevices: [BluetoothAudio.Device] = []
    private var bluetoothEnabled = false
    private var authorizationManager: CBCentralManager?
    private var authorizationCompletion: ((Bool) -> Void)?
    private var loadingOutputs = false
    private var refreshOutputsAgain = false
    private var loadingBluetooth = false
    private var opensInWindow: Bool { defaults.bool(forKey: windowModeKey) }
    private var showsConfirmations: Bool { defaults.object(forKey: confirmationsKey) as? Bool ?? true }

    static func main() {
        let app = NSApplication.shared
        let delegate = AudioShortcutsApp()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configurePresentation()
        let firstLaunch = !defaults.bool(forKey: "HasLaunched") && defaults.object(forKey: "DeviceBindings") == nil
        defaults.set(true, forKey: "HasLaunched")
        do {
            bindings = try DeviceBindings.load(from: defaults)
        } catch {
            bindingsReadable = false
            message = AppError.settingsUnreadable.localizedDescription
        }
        bluetoothEnabled = defaults.bool(forKey: bluetoothEnabledKey) && CBManager.authorization != .notDetermined
        retryShortcuts()
        activityPanel.onClose = { [weak self] in self?.panelDidClose() }
        activityPanel.onResize = { [weak self] in
            guard let self, self.settingsOpen, !self.opensInWindow else { return }
            self.settingsCard.update(self.makeSettingsCard())
        }
        mainWindow.onHide = { [weak self] in self?.panelDidClose() }
        activityPanel.keepsOpen = { [weak self] in self?.settingsCard.isKeyWindow ?? false }
        settingsCard.onDismiss = { [weak self] in self?.settingsCardDismissed() }
        connectionFeedback.showsConfirmations = showsConfirmations
        outputObservation = AudioOutputs.observeChanges { [weak self] in
            self?.refreshOutputs()
        }
        logger.info("Audio Snap launched")
        if opensInWindow || firstLaunch || ProcessInfo.processInfo.arguments.contains("--show-panel") {
            showCurrentPresentation()
        } else {
            loadDevices()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCurrentPresentation()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidResignActive(_ notification: Notification) {
        stopRecording()
    }

    private func configurePresentation() {
        if opensInWindow {
            if let statusItem {
                activityPanel.close()
                NSStatusBar.system.removeStatusItem(statusItem)
                self.statusItem = nil
            }
            NSApp.setActivationPolicy(.regular)
            installWindowMenu()
        } else {
            if NSApp.activationPolicy() == .regular { mainWindow.hide() }
            NSApp.setActivationPolicy(.accessory)
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "headphones", accessibilityDescription: "Audio Snap")
            item.button?.toolTip = "Audio Snap"
            item.button?.target = self
            item.button?.action = #selector(togglePanel)
            statusItem = item
        }
    }

    private func installWindowMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Audio Snap")
        let show = appMenu.addItem(withTitle: "Show Audio Snap", action: #selector(showCurrentPresentation), keyEquivalent: "")
        show.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Audio Snap", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        menu.addItem(appItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        menu.addItem(windowItem)
        NSApp.mainMenu = menu
        NSApp.windowsMenu = windowMenu
    }

    private func toggleSettings() {
        // The click on ••• that just dismissed the card must not reopen it.
        if !settingsOpen, Date().timeIntervalSince(settingsDismissedAt) < 0.4 { return }
        stopRecording()
        settingsOpen.toggle()
        if settingsOpen {
            let parent = opensInWindow ? mainWindow.nsWindow : activityPanel.window
            settingsCard.show(makeSettingsCard(), beside: parent)
        } else {
            settingsCard.hide()
        }
        refreshPanel()
    }

    /// The card closed itself. A click back in the panel closes only the card;
    /// a click anywhere else closes the panel too, like a menu.
    private func settingsCardDismissed() {
        settingsDismissedAt = Date()
        guard settingsOpen else { return }
        settingsOpen = false
        refreshPanel()
        if !opensInWindow, !activityPanel.window.isKeyWindow { activityPanel.close() }
    }

    /// The panel always reopens on the device list, with nothing left recording.
    private func panelDidClose() {
        stopRecording()
        settingsCard.hide()
        guard settingsOpen else { return }
        settingsOpen = false
        refreshPanel()
    }

    /// The ••• button's frame on screen, from the panel's fixed layout. In window mode the panel is
    /// centered in the window, 12 pt below the top of its content.
    /// Beside the menu bar panel the card is as tall as the panel; beside the window it keeps its own size.
    private func makeSettingsCard() -> SettingsCard {
        let hasShortcutProblem = problems.values.contains { !$0.isEmpty }
        var card = SettingsCard(opensInWindow: opensInWindow, loginStatus: SMAppService.mainApp.status,
                                showsConfirmations: showsConfirmations,
                                hasShortcutProblem: hasShortcutProblem,
                                togglePresentation: { [weak self] in self?.togglePresentation() },
                                toggleLogin: { [weak self] in self?.toggleLogin() },
                                toggleConfirmations: { [weak self] in self?.toggleConfirmations() },
                                retry: { [weak self] in self?.retryShortcuts() },
                                quit: { NSApp.terminate(nil) })
        card.rowHeight = SettingsCard.rowHeight(matching: opensInWindow ? nil : activityPanel.window.frame.height,
                                                hasShortcutProblem: hasShortcutProblem)
        return card
    }

    private func toggleConfirmations() {
        defaults.set(!showsConfirmations, forKey: confirmationsKey)
        connectionFeedback.showsConfirmations = showsConfirmations
        refreshPanel()
    }

    private func togglePresentation() {
        if settingsOpen {
            settingsOpen = false
            settingsCard.hide()
        }
        defaults.set(!opensInWindow, forKey: windowModeKey)
        configurePresentation()
        showCurrentPresentation()
    }

    @objc private func showCurrentPresentation() {
        if opensInWindow {
            loadDevices()
            mainWindow.show()
        } else {
            showPanel()
        }
    }

    @objc private func togglePanel() {
        if activityPanel.isShown { activityPanel.close() } else { showPanel() }
    }

    private func showPanel() {
        guard let button = statusItem?.button else { return }
        loadDevices()
        NSApp.activate(ignoringOtherApps: true)
        activityPanel.show(anchor: button)
    }

    private func loadDevices() {
        refreshOutputs()
        if bluetoothEnabled { refreshBluetooth() }
    }

    private func refreshOutputs() {
        guard !loadingOutputs else {
            refreshOutputsAgain = true
            return
        }
        loadingOutputs = true
        refreshPanel()
        AudioOutputs.load { [weak self] devices in
            guard let self else { return }
            self.loadingOutputs = false
            self.outputs = devices
            if self.refreshOutputsAgain {
                self.refreshOutputsAgain = false
                self.refreshOutputs()
            } else {
                self.refreshPanel()
            }
        }
    }

    private var bluetoothAccessDenied: Bool {
        CBManager.authorization == .denied || CBManager.authorization == .restricted
    }

    private func enableBluetooth() {
        bluetoothEnabled = true
        defaults.set(true, forKey: bluetoothEnabledKey)
        authorizeBluetooth { [weak self] allowed in
            if allowed { self?.refreshBluetooth() } else { self?.refreshPanel() }
        }
    }

    private func authorizeBluetooth(_ completion: @escaping (Bool) -> Void) {
        let authorization = CBManager.authorization
        guard authorization == .notDetermined else {
            completion(authorization == .allowedAlways)
            return
        }
        guard authorizationManager == nil else { return }
        authorizationCompletion = completion
        authorizationManager = CBCentralManager(
            delegate: self,
            queue: nil,
            options: [CBCentralManagerOptionShowPowerAlertKey: false]
        )
        refreshPanel()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let authorization = CBManager.authorization
        guard central === authorizationManager,
              authorization != .notDetermined || central.state == .unsupported else { return }
        let completion = authorizationCompletion
        authorizationCompletion = nil
        authorizationManager = nil
        completion?(authorization == .allowedAlways)
    }

    private func refreshBluetooth() {
        guard bluetoothEnabled, !loadingBluetooth else { return }
        guard CBManager.authorization == .allowedAlways else {
            bluetoothDevices = []
            refreshPanel()
            return
        }
        loadingBluetooth = true
        refreshPanel()
        BluetoothAudio.loadDevices { [weak self] devices in
            guard let self else { return }
            self.loadingBluetooth = false
            self.bluetoothDevices = self.bluetoothAccessDenied ? [] : devices
            self.refreshPanel()
        }
    }

    private func currentRows() -> [DeviceRow] {
        let bound = Set(bindings.map(\.target))
        var merged = Set<String>()
        var connected: [DeviceRow] = []
        var disconnected: [DeviceRow] = []
        for device in bluetoothDevices {
            // A connected Bluetooth device is also a playback output. Show it once, as its Bluetooth row,
            // under the name macOS gives its output, and remember that name for when it disconnects.
            let output = outputs.first { $0.transport == "Bluetooth" && BluetoothAudio.output($0, belongsTo: device.id) }
            if let output {
                outputNames[device.id] = output.name
                if !bound.contains(.playbackOutput(uid: output.uid)) { merged.insert(output.uid) }
            }
            let row = DeviceRow(target: .bluetooth(address: device.id), name: outputNames[device.id] ?? device.name,
                                isConnected: device.isConnected || output != nil,
                                isAudioOutput: output?.isDefault ?? false)
            if row.isConnected { connected.append(row) } else { disconnected.append(row) }
        }
        let outputRows = outputs.filter { !merged.contains($0.uid) }.map { device in
            DeviceRow(target: .playbackOutput(uid: device.uid), name: device.name, detail: device.transport,
                      isAvailable: device.isSelectable, isConnected: true, isAudioOutput: device.isDefault)
        }
        var rows = (outputRows + connected).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        rows += disconnected
        let known = Set(rows.map(\.target))
        for binding in bindings where !known.contains(binding.target) {
            rows.append(DeviceRow(target: binding.target, name: fallbackName(for: binding.target), isAvailable: false))
        }
        return rows
    }

    private func fallbackName(for target: AudioTarget) -> String {
        switch target {
        case .playbackOutput: "Saved playback device"
        case .bluetooth: "Saved Bluetooth device"
        }
    }

    private func displayName(for target: AudioTarget) -> String {
        currentRows().first { $0.target == target }?.name ?? fallbackName(for: target)
    }

    private func refreshPanel() {
        let rows = currentRows()
        let names = Dictionary(grouping: rows, by: { $0.name.lowercased() })
        let devices = rows.map { row in
            let sameName = names[row.name.lowercased(), default: []].sorted { $0.target.id < $1.target.id }
            let index = sameName.firstIndex { $0.target == row.target } ?? 0
            let name = sameName.count > 1 ? "\(row.name) (\(index + 1))" : row.name
            let hotkey = bindings.first { $0.target == row.target }?.hotkey
            let isBluetooth: Bool
            if case .bluetooth = row.target { isBluetooth = true } else { isBluetooth = false }
            return ShortcutPanelDevice(id: row.target.id, name: name, detail: row.detail,
                                       isBluetooth: isBluetooth, isAvailable: row.isAvailable, isConnected: row.isConnected,
                                       isAudioOutput: row.isAudioOutput, isConnecting: pendingTarget == row.target,
                                       isRecording: recordingID == row.target.id,
                                       shortcut: hotkey?.configText, keycaps: hotkey?.keycaps ?? [],
                                       warning: problems[row.target.id])
        }
        let panel = ShortcutPanel(devices: devices, loadingDevices: loadingOutputs,
                                  bluetoothEnabled: bluetoothEnabled, bluetoothAccessDenied: bluetoothEnabled && bluetoothAccessDenied,
                                  loadingBluetooth: loadingBluetooth || authorizationManager != nil,
                                  status: message,
                                  opensInWindow: opensInWindow,
                                  showsSettings: settingsOpen,
                                  connect: { [weak self] id in self?.performAction(for: id) },
                                  enableBluetooth: { [weak self] in self?.enableBluetooth() },
                                  startRecording: { [weak self] id in self?.startRecording(id: id) },
                                  cancelRecording: { [weak self] in self?.stopRecording() },
                                  remove: { [weak self] id in self?.removeShortcut(id) },
                                  toggleSettings: { [weak self] in self?.toggleSettings() })
        if opensInWindow { mainWindow.update(panel) } else { activityPanel.update(panel) }
        if settingsOpen { settingsCard.update(makeSettingsCard()) }
    }

    @objc private func retryShortcuts() {
        guard bindingsReadable else { return }
        do {
            if registry == nil { registry = try AudioHotkeyRegistry() }
            for binding in bindings where !registered.contains(binding.hotkey) {
                do {
                    try register(binding.hotkey)
                    problems[binding.target.id] = nil
                } catch {
                    problems[binding.target.id] = error.localizedDescription
                    logger.notice("Could not register a global shortcut")
                }
            }
        } catch {
            let issue = AppError.shortcutServiceUnavailable.localizedDescription
            for binding in bindings { problems[binding.target.id] = issue }
            report(issue)
        }
        refreshPanel()
    }

    private func register(_ hotkey: AudioHotkey) throws {
        if registry == nil { registry = try AudioHotkeyRegistry() }
        guard let registry else { throw AppError.shortcutServiceUnavailable }
        try registry.register(hotkey) { [weak self] in
            guard let self else { return }
            // While a row is recording, pressing an existing shortcut records it instead of running it.
            if self.recordingID != nil, NSApp.isActive {
                self.finishRecording(hotkey)
                return
            }
            guard let binding = self.bindings.first(where: { $0.hotkey == hotkey }) else { return }
            self.perform(binding.target)
        }
        registered.insert(hotkey)
    }

    private func unregister(_ hotkey: AudioHotkey) {
        registry?.unregister(hotkey)
        registered.remove(hotkey)
    }

    /// Arms one row: the next key combination pressed while Audio Snap is active becomes its shortcut.
    /// Keys are read with a local event monitor, so recording never depends on keyboard focus.
    private func startRecording(id: String) {
        guard bindingsReadable else { return }
        stopRecording()
        recordingID = id
        problems[id] = nil
        NSApp.activate(ignoringOtherApps: true)
        recordingMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recordingID != nil else { return event }
            self.recordKey(event)
            return nil
        }
        refreshPanel()
    }

    private func recordKey(_ event: NSEvent) {
        guard let id = recordingID else { return }
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        if flags.isEmpty, event.keyCode == UInt16(kVK_Escape) {
            stopRecording()
            return
        }
        guard !event.isARepeat else { return }
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        guard let hotkey = try? AudioHotkey(keyCode: UInt32(event.keyCode), modifiers: modifiers) else {
            problems[id] = "Hold ⌃, ⌥, ⇧, or ⌘ while you press a key."
            refreshPanel()
            return
        }
        finishRecording(hotkey)
    }

    private func finishRecording(_ hotkey: AudioHotkey) {
        guard let id = recordingID else { return }
        stopRecording()
        guard let row = currentRows().first(where: { $0.target.id == id }) else { return }
        do {
            try save(target: row.target, hotkey: hotkey)
            report("Audio Snap")
        } catch {
            problems[id] = error.localizedDescription
            refreshPanel()
        }
    }

    private func stopRecording() {
        if let recordingMonitor { NSEvent.removeMonitor(recordingMonitor) }
        recordingMonitor = nil
        guard recordingID != nil else { return }
        recordingID = nil
        refreshPanel()
    }

    private func shortcutConflict(id: String, hotkey: AudioHotkey) -> AppError? {
        guard let other = bindings.first(where: { $0.target.id != id && $0.hotkey == hotkey }) else { return nil }
        return .alreadyAssigned(displayName(for: other.target))
    }

    private func save(target: AudioTarget, hotkey: AudioHotkey) throws {
        if let conflict = shortcutConflict(id: target.id, hotkey: hotkey) { throw conflict }
        let replacement = DeviceBinding(target: target, hotkey: hotkey)
        let previous = bindings.first { $0.target == target }
        var updated = bindings
        if let index = updated.firstIndex(where: { $0.target == target }) {
            updated[index] = replacement
        } else {
            updated.append(replacement)
        }
        let mustRegister = !registered.contains(hotkey)
        if mustRegister { try register(hotkey) }
        do {
            try DeviceBindings.save(updated, to: defaults)
        } catch {
            if mustRegister { unregister(hotkey) }
            throw error
        }
        bindings = updated
        if let previous, previous.hotkey != hotkey { unregister(previous.hotkey) }
        problems[target.id] = nil
    }

    private func removeShortcut(_ id: String) {
        guard bindingsReadable, let removed = bindings.first(where: { $0.target.id == id }) else { return }
        let updated = bindings.filter { $0.target.id != id }
        do {
            try DeviceBindings.save(updated, to: defaults)
            bindings = updated
            unregister(removed.hotkey)
            problems[id] = nil
        } catch {
            report("Couldn’t remove the shortcut")
        }
        refreshPanel()
    }

    private func performAction(for id: String) {
        guard let row = currentRows().first(where: { $0.target.id == id }) else { return }
        perform(row.target)
    }

    private func perform(_ target: AudioTarget) {
        let name = displayName(for: target)
        guard pendingTarget == nil else {
            connectionFeedback.show(.busy, device: name)
            return
        }
        switch target {
        case .playbackOutput(let uid):
            pendingTarget = target
            connectionFeedback.show(.switching, device: name)
            refreshPanel()
            AudioOutputs.select(uid: uid) { [weak self] result in
                guard let self else { return }
                switch result {
                case .success(.switched): self.finish(.outputSelected, name: name, message: "Playback output switched")
                case .success(.alreadySelected): self.finish(.alreadySelected, name: name, message: "Playback output already active")
                case .failure(let error): self.finish(.unavailable, name: name, message: error.localizedDescription)
                }
                self.refreshOutputs()
            }
        case .bluetooth(let address):
            guard authorizationManager == nil else {
                connectionFeedback.show(.busy, device: name)
                return
            }
            bluetoothEnabled = true
            defaults.set(true, forKey: bluetoothEnabledKey)
            authorizeBluetooth { [weak self] allowed in
                self?.connectBluetooth(address: address, name: name, allowed: allowed)
            }
        }
    }

    private func connectBluetooth(address: String, name: String, allowed: Bool) {
        guard allowed else {
            connectionFeedback.show(.unavailable, device: name)
            report("Allow Bluetooth for Audio Snap in Privacy & Security settings.")
            return
        }
        guard pendingTarget == nil else {
            connectionFeedback.show(.busy, device: name)
            return
        }
        pendingTarget = .bluetooth(address: address)
        connectionFeedback.show(.connecting, device: name)
        refreshPanel()
        BluetoothAudio.connect(id: address) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let outcome):
                self.playThrough(address: address, name: name, outcome: outcome)
            case .failure(let error):
                self.finish(.unavailable, name: name, message: error.localizedDescription)
                self.loadDevices()
            }
        }
    }

    /// After connecting, send the Mac's sound to the device, so its shortcut also switches back to it
    /// when it was already connected but another output was playing.
    private func playThrough(address: String, name: String, outcome: BluetoothAudio.ConnectionOutcome) {
        let wasConnected = outcome == .alreadyConnected
        BluetoothAudio.waitForPlaybackOutput(id: address, timeout: wasConnected ? 2 : 8) { [weak self] uid in
            guard let self else { return }
            guard let uid else {
                self.finish(wasConnected ? .alreadyConnected : .connected, name: name,
                            message: wasConnected ? "\(name) is already connected" : "Connected to \(name)")
                self.loadDevices()
                return
            }
            AudioOutputs.select(uid: uid) { [weak self] result in
                guard let self else { return }
                switch result {
                case .success(.switched):
                    self.finish(wasConnected ? .outputSelected : .connected, name: name, message: "Playing on \(name)")
                case .success(.alreadySelected):
                    self.finish(wasConnected ? .alreadySelected : .connected, name: name,
                                message: wasConnected ? "\(name) is already playing" : "Connected to \(name)")
                case .failure(let error):
                    self.finish(wasConnected ? .alreadyConnected : .connected, name: name, message: error.localizedDescription)
                }
                self.loadDevices()
            }
        }
    }

    private func finish(_ state: ConnectionFeedbackState, name: String, message: String) {
        pendingTarget = nil
        connectionFeedback.show(state, device: name)
        logger.info("Audio action finished")
        // Success shows in the row and the on-screen badge; only problems stay in the panel.
        switch state {
        case .connected, .alreadyConnected, .outputSelected, .alreadySelected: report("Audio Snap")
        default: report(message)
        }
    }

    private func report(_ message: String) {
        self.message = message
        refreshPanel()
    }

    private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
                return
            }
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            report("Couldn’t change Open at Login: \(error.localizedDescription)")
        }
        refreshPanel()
    }

    private enum AppError: LocalizedError {
        case alreadyAssigned(String)
        case shortcutServiceUnavailable
        case settingsUnreadable
        var errorDescription: String? {
            switch self {
            case .alreadyAssigned(let name): "This shortcut is already assigned to \(name)."
            case .shortcutServiceUnavailable: "macOS couldn’t start global shortcut registration. Reopen Audio Snap and try again."
            case .settingsUnreadable: "Saved shortcuts could not be read. Audio Snap kept your original settings."
            }
        }
    }
}
