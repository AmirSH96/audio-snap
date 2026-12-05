import AppKit
import SwiftUI

final class MainWindowPresenter: NSObject, NSWindowDelegate {
    private let window: NSWindow
    var onHide: (() -> Void)?
    var nsWindow: NSWindow { window }
    private var hostingView: NSHostingView<ShortcutWindowContent>?

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 428, height: 370),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Audio Snap"
        window.titleVisibility = .hidden
        window.contentMinSize = NSSize(width: Self.minContentWidth, height: 220)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    func update(_ content: ShortcutPanel) {
        let view = ShortcutWindowContent(content: content)
        if let hostingView {
            hostingView.rootView = view
        } else {
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            hostingView = host
            window.contentView = host
        }
    }

    func show() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private static let minContentWidth: CGFloat = 428
    private var extraWidth: CGFloat = 0

    /// Widens the window by `extra` points for the settings drawer, or back with 0. The device list
    /// keeps its place because the content stays centered and the window grows by exactly the drawer.
    func setExtraWidth(_ extra: CGFloat) {
        let delta = extra - extraWidth
        guard abs(delta) > 0.5 else { return }
        extraWidth = extra
        window.contentMinSize = NSSize(width: Self.minContentWidth + extra, height: window.contentMinSize.height)
        var content = window.contentRect(forFrameRect: window.frame)
        content.size.width = max(content.width + delta, window.contentMinSize.width)
        var frame = window.frameRect(forContentRect: content)
        if let visible = window.screen?.visibleFrame, frame.maxX > visible.maxX {
            frame.origin.x = max(visible.minX, visible.maxX - frame.width)
        }
        window.setFrame(frame, display: true, animate: false)
    }

    func hide() {
        window.orderOut(nil)
        onHide?()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }

}

private struct ShortcutWindowContent: View {
    let content: ShortcutPanel

    var body: some View {
        ScrollView {
            content.padding(12)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
