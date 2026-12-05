import AppKit
import ServiceManagement
import SwiftUI

/// The settings card. It opens in its own small glass window that drops down from the ••• button,
/// like the pull-down menu it replaced.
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

    static let width: CGFloat = 244
    static let radius: CGFloat = 14
    private static let padding: CGFloat = 6
    private static let rowHeight: CGFloat = 28
    private var padding: CGFloat { Self.padding }
    private var rowHeight: CGFloat { Self.rowHeight }

    /// Every row has a fixed height, so the card's size is known without measuring the view.
    static func size(hasShortcutProblem: Bool) -> NSSize {
        let rows = 4 + (hasShortcutProblem ? 1 : 0)
        return NSSize(width: width, height: padding * 2 + CGFloat(rows) * rowHeight + 9)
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

/// Shows the settings card in a borderless glass window that drops down from the ••• button,
/// like the pull-down menu it replaced, and may extend past the panel's edge.
final class SettingsCardWindow {
    /// Called when the card closes itself: Esc, or focus moving elsewhere.
    var onDismiss: (() -> Void)?
    private(set) var isShown = false
    var isKeyWindow: Bool { window.isKeyWindow }

    private let window = CardWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
    private let container = NSView()
    private var hostingView: NSHostingView<SettingsCard>?
    private var anchor = NSRect.zero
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

    /// `anchor` is the ••• button's frame in screen coordinates.
    func show(_ card: SettingsCard, below anchor: NSRect, in parent: NSWindow) {
        self.anchor = anchor
        install(card)
        place(on: parent.screen)
        if window.parent !== parent {
            window.parent?.removeChildWindow(window)
            parent.addChildWindow(window, ordered: .above)
        }
        isShown = true
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.alphaValue = animate ? 0 : 1
        window.makeKeyAndOrderFront(nil)
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                window.animator().alphaValue = 1
            }
        }
    }

    func update(_ card: SettingsCard) {
        guard isShown else { return }
        install(card)
        place(on: window.parent?.screen)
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
        let size = SettingsCard.size(hasShortcutProblem: card.hasShortcutProblem)
        container.frame = NSRect(origin: .zero, size: size)
        backdrop?.frame = container.bounds
        host.frame = container.bounds
        window.setContentSize(size)
    }

    /// Like a pull-down menu: the card's left edge lines up with the button's, just below it,
    /// shifted left only if it would run off the screen.
    private func place(on screen: NSScreen?) {
        let size = window.frame.size
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(origin: .zero, size: size)
        let x = min(max(anchor.minX, visible.minX + 8), visible.maxX - size.width - 8)
        let y = max(anchor.minY - 6 - size.height, visible.minY + 8)
        window.setFrameOrigin(NSPoint(x: x, y: y))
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
