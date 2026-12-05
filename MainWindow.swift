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
        window.contentMinSize = NSSize(width: 428, height: 220)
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
