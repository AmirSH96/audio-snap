import AppKit

enum ConnectionFeedbackState {
    case connecting, connected, alreadyConnected, switching, outputSelected, alreadySelected, unavailable, busy
}

final class ConnectionFeedback {
    /// When false, only problems are shown, so a shortcut never fails silently.
    var showsConfirmations = true
    private let panel = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 340, height: 68),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private var dismissal: DispatchWorkItem?
    private var generation = 0

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.becomesKeyOnlyIfNeeded = true

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.masksToBounds = true

        icon.imageScaling = .scaleProportionallyDown
        icon.setContentHuggingPriority(.required, for: .horizontal)
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .labelColor
        detail.font = .systemFont(ofSize: 12, weight: .regular)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingTail
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let text = NSStackView(views: [title, detail])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 3
        let row = NSStackView(views: [icon, text])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18),
            row.centerYAnchor.constraint(equalTo: background.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 28),
            icon.heightAnchor.constraint(equalToConstant: 28),
            title.widthAnchor.constraint(lessThanOrEqualToConstant: 258),
            detail.widthAnchor.constraint(lessThanOrEqualToConstant: 258)
        ])
        panel.contentView = background
    }

    func show(_ state: ConnectionFeedbackState, device: String) {
        if !showsConfirmations, state != .unavailable, state != .busy { return }
        guard let screen = NSScreen.main else { return }
        generation += 1
        let currentGeneration = generation
        dismissal?.cancel()

        let content: (String, String, String, NSColor, TimeInterval)
        switch state {
        case .connecting:
            content = ("Connecting", device, "arrow.clockwise", .systemBlue, 8.0)
        case .connected:
            content = ("Connected", device, "checkmark.circle.fill", .systemGreen, 1.5)
        case .alreadyConnected:
            content = ("Already connected", device, "checkmark.circle.fill", .systemGreen, 1.5)
        case .switching:
            content = ("Switching playback output", device, "arrow.clockwise", .systemBlue, 2.0)
        case .outputSelected:
            content = ("Playback output switched", device, "checkmark.circle.fill", .systemGreen, 1.5)
        case .alreadySelected:
            content = ("Playback output already active", device, "checkmark.circle.fill", .systemGreen, 1.5)
        case .unavailable:
            content = ("Device unavailable", device, "exclamationmark.circle.fill", .systemOrange, 2.2)
        case .busy:
            content = ("Audio Snap is busy", device, "clock", .systemOrange, 1.5)
        }
        title.stringValue = content.0
        detail.stringValue = content.1
        icon.image = NSImage(systemSymbolName: content.2, accessibilityDescription: content.0)
        icon.contentTintColor = content.3
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.maxY - size.height - 24))
        panel.orderFrontRegardless()

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == currentGeneration else { return }
            self.panel.orderOut(nil)
            self.dismissal = nil
        }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + content.4, execute: work)
    }
}
