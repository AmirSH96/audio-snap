import AppKit
import Carbon
import SwiftUI

struct ShortcutRecorder: View {
    let onCapture: (AudioHotkey) -> Void
    let onCancel: () -> Void
    let onError: (String) -> Void
    let register: (UUID, ((AudioHotkey) -> Bool)?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Press a shortcut")
                .font(.system(size: 12, weight: .medium))
                .accessibilityAddTraits(.isHeader)
            RecorderKeyView(onCapture: onCapture, onCancel: onCancel,
                            onError: onError, register: register)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
    }
}

private struct RecorderKeyView: NSViewRepresentable {
    let onCapture: (AudioHotkey) -> Void
    let onCancel: () -> Void
    let onError: (String) -> Void
    let register: (UUID, ((AudioHotkey) -> Bool)?) -> Void

    func makeNSView(context: Context) -> ShortcutCaptureNSView {
        let view = ShortcutCaptureNSView()
        update(view)
        return view
    }

    func updateNSView(_ nsView: ShortcutCaptureNSView, context: Context) {
        update(nsView)
    }

    static func dismantleNSView(_ nsView: ShortcutCaptureNSView, coordinator: ()) {
        nsView.unregisterCapture()
    }

    private func update(_ view: ShortcutCaptureNSView) {
        view.onCapture = onCapture
        view.onCancel = onCancel
        view.onError = onError
        view.register = register
        if view.window != nil { view.registerCapture() }
    }
}

private final class ShortcutCaptureNSView: NSView {
    private static let supportedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    private let captureID = UUID()
    private var keyMonitor: Any?
    var onCapture: (AudioHotkey) -> Void = { _ in }
    var onCancel: () -> Void = {}
    var onError: (String) -> Void = { _ in }
    var register: (UUID, ((AudioHotkey) -> Bool)?) -> Void = { _, _ in }

    override var acceptsFirstResponder: Bool { true }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else {
            unregisterCapture()
            return
        }
        // A local monitor sees key presses before the responder chain, so a SwiftUI focus change
        // made while the editor switches into recording cannot take the keys away from the recorder.
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, self.capture(event) else { return event }
                return nil
            }
        }
        registerCapture()
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            window.makeFirstResponder(self)
        }
    }

    func registerCapture() {
        register(captureID, { [weak self] hotkey in
            guard let self, let window = self.window, window.isKeyWindow else { return false }
            self.onCapture(hotkey)
            return true
        })
    }

    func unregisterCapture() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        register(captureID, nil)
    }

    private func capture(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, let window, event.window === window, window.isKeyWindow else { return false }
        let keyCode = UInt32(event.keyCode)
        let flags = event.modifierFlags.intersection(Self.supportedModifiers)
        if flags.isEmpty, keyCode == UInt32(kVK_Escape) {
            onCancel()
            return true
        }
        // Bare Tab moves focus. A modified Tab or Escape is a shortcut candidate.
        if flags.isEmpty, keyCode == UInt32(kVK_Tab) { return false }
        guard !event.isARepeat else { return true }

        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }

        do {
            onCapture(try AudioHotkey(keyCode: keyCode, modifiers: modifiers))
        } catch {
            onError(error.localizedDescription)
        }
        return true
    }
}
