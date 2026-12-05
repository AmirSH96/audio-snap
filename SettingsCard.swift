import AppKit
import ServiceManagement
import SwiftUI

/// The settings card. It opens in its own small glass window beside the panel, so it never
/// covers the device list.
struct SettingsCard: View {
    let opensInWindow: Bool
    let loginStatus: SMAppService.Status
    let showsConfirmations: Bool
    let hasShortcutProblem: Bool
    let togglePresentation: () -> Void
    let toggleLogin: () -> Void
    let toggleConfirmations: () -> Void
    let retry: () -> Void
    let quit: () -> Void
    /// Set with `rowHeight(matching:hasShortcutProblem:)` so the card can be as tall as the panel.
    var rowHeight: CGFloat = 28

    static let width: CGFloat = 244
    static let radius: CGFloat = 14
    private static let padding: CGFloat = 6
    private static let dividerHeight: CGFloat = 9
    private var padding: CGFloat { Self.padding }

    private static func rowCount(hasShortcutProblem: Bool) -> Int { 4 + (hasShortcutProblem ? 1 : 0) }

    /// The row height that makes the card exactly `height` tall, so its top and bottom line up
    /// with the panel's. Kept between 24 and 32 pt; outside that the card keeps its own size.
    static func rowHeight(matching height: CGFloat?, hasShortcutProblem: Bool) -> CGFloat {
        guard let height else { return 28 }
        let rows = CGFloat(rowCount(hasShortcutProblem: hasShortcutProblem))
        return min(max((height - padding * 2 - dividerHeight) / rows, 24), 32)
    }

    /// Every row has a fixed height, so the card's size is known without measuring the view.
    var size: NSSize {
        let rows = CGFloat(Self.rowCount(hasShortcutProblem: hasShortcutProblem))
        return NSSize(width: Self.width, height: padding * 2 + rows * rowHeight + Self.dividerHeight)
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hoveredID: String? = nil

    private var accent: Color {
        colorScheme == .dark ? Color(red: 0.71, green: 0.73, blue: 1) : Color(red: 0.23, green: 0.23, blue: 0.64)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("window", symbol: "macwindow", title: "Show as Window", isOn: opensInWindow, action: togglePresentation)
            if loginStatus == .requiresApproval {
                row("login", symbol: "power", title: "Approve Open at Login…", action: toggleLogin)
            } else {
                row("login", symbol: "power", title: "Open at Login", isOn: loginStatus == .enabled, action: toggleLogin)
            }
            row("confirmations", symbol: "checkmark.bubble", title: "Show Confirmations",
                isOn: showsConfirmations, action: toggleConfirmations)
            if hasShortcutProblem {
                row("retry", symbol: "arrow.clockwise", title: "Retry Shortcuts", action: retry)
            }
            Divider()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            row("quit", symbol: "xmark", title: "Quit Audio Snap", destructive: true, action: quit)
        }
        .padding(padding)
        .frame(width: Self.width)
        .background {
            // With Reduce Transparency there is no glass backdrop, so the card paints its own.
            if reduceTransparency {
                RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                    .fill(colorScheme == .dark ? Color(red: 0.09, green: 0.10, blue: 0.16) : Color(red: 0.97, green: 0.97, blue: 0.99))
            }
        }
        .tint(accent)
    }

    /// A 28 pt menu-style row: a mini switch when `isOn` is given, otherwise the row is the action.
    /// Only the label area takes row clicks, so a click on the switch is never handled twice.
    private func row(_ id: String, symbol: String, title: String, isOn: Bool? = nil, destructive: Bool = false,
                     action: @escaping () -> Void) -> some View {
        let hovered = hoveredID == id
        return HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(destructive ? Color.red : Color.secondary)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(destructive ? Color.red : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
            }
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
            }
        }
        .padding(.horizontal, 8)
        .frame(height: rowHeight)
        .background(RoundedRectangle(cornerRadius: Self.radius - padding, style: .continuous)
            .fill(hovered ? Color.primary.opacity(0.08) : .clear))
        .onHover { inside in
            if inside { hoveredID = id } else if hoveredID == id { hoveredID = nil }
        }
    }
}

/// Shows the settings card in a borderless glass window next to the panel, top edges lined up,
/// on whichever side has room.
final class SettingsCardWindow {
    /// Called when the card closes itself: Esc, or focus moving elsewhere.
    var onDismiss: (() -> Void)?
    private(set) var isShown = false
    var isKeyWindow: Bool { window.isKeyWindow }

    private let window = CardWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
    private let container = NSView()
    private var hostingView: NSHostingView<SettingsCard>?
    /// The side of the panel the card sits on, kept while it is open so updates don't make it jump.
    private var side: Side = .right
    private enum Side { case right, left, below }
    /// Liquid Glass on macOS 26 and later, a blurred menu material before that, nothing with Reduce Transparency.
    private let backdrop: NSView? = {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency { return nil }
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = SettingsCard.radius
            return glass
        }
        let blur = NSVisualEffectView()
        blur.material = .menu
        blur.blendingMode = .behindWindow
        blur.state = .active
        return blur
    }()

    init() {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .statusBar
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        container.wantsLayer = true
        container.layer?.cornerRadius = SettingsCard.radius
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        if let backdrop { container.addSubview(backdrop) }
        window.contentView = container
        window.onCancel = { [weak self] in self?.dismiss() }
        window.onResignKey = { [weak self] in self?.dismiss() }
    }

    /// Opens the card beside `parent`, outside it, so it never covers the panel.
    func show(_ card: SettingsCard, beside parent: NSWindow) {
        install(card)
        side = preferredSide(for: parent)
        let target = frame(beside: parent)
        if window.parent !== parent {
            window.parent?.removeChildWindow(window)
            parent.addChildWindow(window, ordered: .above)
        }
        isShown = true
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            window.setFrame(target, display: true)
            window.alphaValue = 1
            window.makeKeyAndOrderFront(nil)
            return
        }
        // Slide out a few points from the panel's edge while fading in.
        let nudge: CGFloat = side == .left ? 6 : side == .right ? -6 : 0
        window.setFrame(target.offsetBy(dx: nudge, dy: side == .below ? 6 : 0), display: true)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().setFrame(target, display: true)
            window.animator().alphaValue = 1
        }
    }

    func update(_ card: SettingsCard) {
        guard isShown else { return }
        install(card)
        if let parent = window.parent { window.setFrame(frame(beside: parent), display: true) }
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        window.parent?.removeChildWindow(window)
        window.orderOut(nil)
    }

    private func dismiss() {
        guard isShown else { return }
        hide()
        onDismiss?()
    }

    private func install(_ card: SettingsCard) {
        let host: NSHostingView<SettingsCard>
        if let hostingView {
            host = hostingView
            host.rootView = card
        } else {
            host = NSHostingView(rootView: card)
            container.addSubview(host)
            hostingView = host
        }
        let size = card.size
        container.frame = NSRect(origin: .zero, size: size)
        backdrop?.frame = container.bounds
        host.frame = container.bounds
        window.setContentSize(size)
    }

    /// Next to the panel with a small gap and their top edges lined up: on the right, where
    /// the ••• button is, or on the left when the right side runs off the screen.
    private static let gap: CGFloat = 8

    private func visibleFrame(of parent: NSWindow) -> NSRect {
        (parent.screen ?? NSScreen.main)?.visibleFrame ?? parent.frame.insetBy(dx: -1000, dy: -1000)
    }

    private func preferredSide(for parent: NSWindow) -> Side {
        let width = window.frame.width, panel = parent.frame, visible = visibleFrame(of: parent)
        if panel.maxX + Self.gap + width <= visible.maxX - 4 { return .right }
        if panel.minX - Self.gap - width >= visible.minX + 4 { return .left }
        return .below
    }

    private func frame(beside parent: NSWindow) -> NSRect {
        let size = window.frame.size, panel = parent.frame, visible = visibleFrame(of: parent)
        var origin: NSPoint
        switch side {
        case .right: origin = NSPoint(x: panel.maxX + Self.gap, y: panel.maxY - size.height)
        case .left: origin = NSPoint(x: panel.minX - Self.gap - size.width, y: panel.maxY - size.height)
        case .below: origin = NSPoint(x: panel.maxX - size.width, y: panel.minY - Self.gap - size.height)
        }
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        origin.y = min(max(origin.y, visible.minY + 4), visible.maxY - size.height)
        return NSRect(origin: origin, size: size)
    }
}

private final class CardWindow: NSPanel {
    var onCancel: (() -> Void)?
    var onResignKey: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }

    override func resignKey() {
        super.resignKey()
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isKeyWindow else { return }
            self.onResignKey?()
        }
    }
}
