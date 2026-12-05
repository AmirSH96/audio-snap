import AppKit
import SwiftUI

final class ActivityPanel {
    private(set) var isShown = false
    var onClose: (() -> Void)?
    /// Asked first when Esc is pressed; returning true (the settings drawer closed) keeps the panel open.
    var handlesCancel: (() -> Bool)?
    /// The side the settings drawer opens on. The device list stays put under the menu bar icon
    /// and the panel grows toward the drawer.
    var drawerLeading = false { didSet { surface.pinsContentTrailing = drawerLeading } }
    private let panel = ActivityWindow(
        contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true
    )
    private let surface = ActivitySurface()
    private var hostingView: NSHostingView<MeasuredActivityContent>?
    private var anchorFrame = NSRect.zero
    private var targetFrame = NSRect.zero
    private var contentSize = NSSize(width: 404, height: 220)
    private var transition = 0
    private var isOpening = false
    private var isResizingWidth = false
    /// The device list's own height, which the panel shrinks back to when the drawer closes.
    private var mainColumnHeight: CGFloat = 0
    private static let resizeTiming = CAMediaTimingFunction(controlPoints: 0.19, 0.76, 0.24, 1)

    init() {
        panel.contentView = surface
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onCancel = { [weak self] in
            guard let self, !(self.handlesCancel?() ?? false) else { return }
            self.close()
        }
        panel.onResignKey = { [weak self] in self?.close() }
    }

    func update(_ content: ShortcutPanel) {
        let view = MeasuredActivityContent(content: content, onSize: { [weak self] size in
            guard size.width > 0, size.height > 0 else { return }
            // Wait until SwiftUI completes its layout pass before resizing the window.
            DispatchQueue.main.async { self?.updateSize(size) }
        }, onMainColumnHeight: { [weak self] height in self?.mainColumnHeight = height })
        if let hostingView {
            hostingView.rootView = view
        } else {
            let host = NSHostingView(rootView: view)
            host.sizingOptions = .intrinsicContentSize
            hostingView = host
            surface.install(host)
        }
    }

    func show(anchor: NSStatusBarButton) {
        guard let hostingView, let anchorWindow = anchor.window else { return }
        if isShown { panel.makeKey(); return }
        transition += 1
        let openingID = transition
        anchorFrame = anchorWindow.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let fitted = hostingView.fittingSize
        if fitted.width > 0, fitted.height > 0 { updateSize(fitted) }
        surface.contentSize = contentSize
        targetFrame = expandedFrame()
        isShown = true

        if reduceMotion {
            surface.showContent(true)
            surface.setExpanded(true)
            panel.hasShadow = true
            panel.setFrame(targetFrame, display: true)
            panel.ignoresMouseEvents = false
            panel.makeKeyAndOrderFront(nil)
            return
        }

        isOpening = true
        panel.hasShadow = false
        surface.showContent(false)
        panel.setFrame(targetFrame, display: true)
        surface.setAnchor(x: anchorFrame.midX - targetFrame.minX, y: targetFrame.maxY - anchorFrame.midY,
                          size: compactFrame().size)
        surface.setExpanded(false)
        panel.ignoresMouseEvents = true
        panel.makeKeyAndOrderFront(nil)
        surface.animate(expanded: true, duration: 0.34,
                        timing: CAMediaTimingFunction(controlPoints: 0.19, 0.76, 0.24, 1)) { [weak self] in
            guard let self, self.transition == openingID, self.isShown else { return }
            self.isOpening = false
            self.panel.hasShadow = true
            self.panel.ignoresMouseEvents = false
            self.resizeIfNeeded()
        }
        surface.showContent(true, duration: 0.18)
    }

    func close() {
        guard isShown else { return }
        transition += 1
        let closingID = transition
        isShown = false
        isOpening = false
        onClose?()
        if reduceMotion { panel.orderOut(nil); return }

        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        surface.showContent(false, duration: 0.12)
        surface.animate(expanded: false, duration: 0.24,
                        timing: CAMediaTimingFunction(controlPoints: 0.38, 0, 0.62, 1)) { [weak self] in
            guard let self, self.transition == closingID else { return }
            self.panel.orderOut(nil)
        }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchorFrame.midX, y: anchorFrame.midY)) } ?? NSScreen.main
    }

    private func compactFrame() -> NSRect {
        let width: CGFloat = max(32, anchorFrame.width)
        let height: CGFloat = min(28, max(22, anchorFrame.height - 3))
        return NSRect(x: anchorFrame.midX - width / 2, y: anchorFrame.midY - height / 2, width: width, height: height)
    }

    /// True when a drawer `width` wide has to open on the left: there is no room for it on the
    /// right of the device list, and there is on the left.
    func drawerOpensLeading(width: CGFloat) -> Bool {
        guard let visible = screen?.visibleFrame else { return false }
        let main = min(ShortcutPanel.width, visible.width - 16)
        let left = min(max(anchorFrame.midX - main / 2, visible.minX + 8), visible.maxX - main - 8)
        return left + main + width > visible.maxX - 8 && left - width >= visible.minX + 8
    }

    /// Slides the panel's edge back over the settings drawer, keeping the device list in place,
    /// then calls `completion` so the drawer can be removed out of sight.
    func collapseDrawer(_ completion: @escaping () -> Void) {
        let extra = targetFrame.width - min(ShortcutPanel.width, targetFrame.width)
        guard isShown, !isOpening, extra > 0.5 else { completion(); return }
        var frame = targetFrame
        if drawerLeading { frame.origin.x += extra }
        frame.size.width -= extra
        if mainColumnHeight > 0, mainColumnHeight < frame.height {
            frame.origin.y = frame.maxY - mainColumnHeight
            frame.size.height = mainColumnHeight
        }
        animateWidth(to: frame, duration: 0.22) { [weak self] in
            // The drawer is out of sight; size for the content without it so nothing re-expands
            // before SwiftUI reports the new size.
            self?.contentSize = frame.size
            completion()
        }
    }

    private func expandedFrame() -> NSRect {
        guard let visible = screen?.visibleFrame else { return NSRect(origin: anchorFrame.origin, size: contentSize) }
        let width = min(contentSize.width, max(1, visible.width - 16))
        let top = min(anchorFrame.minY, visible.maxY)
        let height = min(contentSize.height, max(1, top - visible.minY - 8))
        // The device list is centered under the icon; anything wider is the drawer, on its side.
        let main = min(ShortcutPanel.width, width)
        let drawer = drawerLeading ? width - main : 0
        let left = min(max(anchorFrame.midX - main / 2 - drawer, visible.minX + 8), visible.maxX - width - 8)
        return NSRect(x: left, y: top - height, width: width, height: height)
    }

    private func animateWidth(to frame: NSRect, duration: TimeInterval, completion: (() -> Void)? = nil) {
        targetFrame = frame
        isResizingWidth = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = Self.resizeTiming
            panel.animator().setFrame(frame, display: true)
        }, completionHandler: { [weak self] in
            guard let self else { return }
            self.isResizingWidth = false
            completion?()
            self.resizeIfNeeded()
        })
    }

    private func updateSize(_ size: NSSize) {
        guard abs(size.height - contentSize.height) > 0.5 || abs(size.width - contentSize.width) > 0.5 else { return }
        contentSize = size
        resizeIfNeeded()
    }

    private func resizeIfNeeded() {
        guard isShown, !isOpening, !isResizingWidth else { return }
        surface.contentSize = contentSize
        let next = expandedFrame()
        if next != targetFrame {
            // The drawer opening: the glass grows sideways and uncovers it.
            if abs(next.width - targetFrame.width) > 0.5, !reduceMotion {
                animateWidth(to: next, duration: 0.3)
                return
            }
            targetFrame = next
            panel.setFrame(next, display: false)
        }
        surface.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
    }

}

private final class ActivityWindow: NSPanel {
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

private final class ActivitySurface: NSView {
    var contentSize = NSSize(width: 404, height: 220) { didSet { needsLayout = true } }
    /// While the panel is narrower than its content (the drawer sliding in or out), keep the content's
    /// trailing edge in view instead of its leading one, so the device list never moves.
    var pinsContentTrailing = false { didSet { needsLayout = true } }
    private weak var contentView: NSView?
    private let glyph = NSImageView()
    private let shell = CALayer()
    /// Liquid Glass on macOS 26 and later, a blurred popover material before that, and nothing
    /// (an opaque layer) when Reduce Transparency is on.
    private let backdrop: NSView? = {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency { return nil }
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 19
            return glass
        }
        let blur = NSVisualEffectView()
        blur.material = .popover
        blur.blendingMode = .behindWindow
        blur.state = .active
        return blur
    }()
    private var animationGeneration = 0
    private var anchorPosition = CGPoint.zero
    private var anchorSize = CGSize.zero
    private var glyphPosition = CGPoint.zero
    private var isExpanded = true
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        shell.backgroundColor = NSColor.white.cgColor
        shell.cornerCurve = .continuous
        layer?.mask = shell
        if let backdrop { addSubview(backdrop) }
        glyph.image = NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)
        glyph.imageScaling = .scaleProportionallyDown
        glyph.setAccessibilityElement(false)
        addSubview(glyph)
        updateColors()
    }

    required init?(coder: NSCoder) { nil }

    func install(_ content: NSView) {
        contentView = content
        addSubview(content, positioned: .above, relativeTo: glyph)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if isExpanded {
            shell.bounds = bounds
            shell.position = NSPoint(x: bounds.midX, y: bounds.midY)
        }
        CATransaction.commit()
        backdrop?.frame = bounds
        let x = pinsContentTrailing ? bounds.width - contentSize.width : 0
        contentView?.frame = NSRect(x: x, y: 0, width: contentSize.width, height: contentSize.height)
        glyph.frame = NSRect(x: glyphPosition.x - 8, y: glyphPosition.y - 8, width: 16, height: 16)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.backgroundColor = backdrop != nil ? NSColor.clear.cgColor
            : (dark ? NSColor(srgbRed: 0.09, green: 0.10, blue: 0.16, alpha: 1)
                    : NSColor(srgbRed: 0.95, green: 0.96, blue: 0.99, alpha: 1)).cgColor
        glyph.contentTintColor = dark ? NSColor(srgbRed: 0.71, green: 0.73, blue: 1, alpha: 1)
                                     : NSColor(srgbRed: 0.23, green: 0.23, blue: 0.64, alpha: 1)
    }

    func setAnchor(x: CGFloat, y: CGFloat, size: NSSize) {
        anchorSize = size
        anchorPosition = NSPoint(x: min(max(x, size.width / 2), bounds.width - size.width / 2),
                                 y: min(max(y, size.height / 2), bounds.height - size.height / 2))
        glyphPosition = anchorPosition
        isExpanded = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shell.bounds = NSRect(origin: .zero, size: size)
        shell.position = anchorPosition
        shell.cornerRadius = min(19, size.height / 2)
        CATransaction.commit()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    func setExpanded(_ expanded: Bool) {
        animationGeneration += 1
        shell.removeAllAnimations()
        isExpanded = expanded
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shell.bounds = expanded ? bounds : NSRect(origin: .zero, size: anchorSize)
        shell.position = expanded ? NSPoint(x: bounds.midX, y: bounds.midY) : anchorPosition
        shell.cornerRadius = expanded ? 19 : min(19, anchorSize.height / 2)
        CATransaction.commit()
    }

    func animate(expanded: Bool, duration: TimeInterval, timing: CAMediaTimingFunction,
                 completion: @escaping () -> Void) {
        animationGeneration += 1
        let generation = animationGeneration
        let current = shell.presentation()
        let fromBounds = current?.bounds ?? shell.bounds
        let fromPosition = current?.position ?? shell.position
        let fromRadius = current?.cornerRadius ?? shell.cornerRadius
        let toBounds = expanded ? bounds : NSRect(origin: .zero, size: anchorSize)
        let targetPosition = expanded ? NSPoint(x: bounds.midX, y: bounds.midY) : anchorPosition
        let toRadius: CGFloat = expanded ? 19 : min(19, anchorSize.height / 2)

        shell.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shell.bounds = toBounds
        shell.position = targetPosition
        shell.cornerRadius = toRadius
        CATransaction.commit()

        func add(_ key: String, from: Any, to: Any) {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = from
            animation.toValue = to
            animation.duration = duration
            animation.timingFunction = timing
            shell.add(animation, forKey: key)
        }
        CATransaction.begin()
        add("bounds", from: fromBounds, to: toBounds)
        add("position", from: fromPosition, to: targetPosition)
        add("cornerRadius", from: fromRadius, to: toRadius)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.animationGeneration == generation else { return }
            self.isExpanded = expanded
            completion()
        }
        CATransaction.commit()
    }

    func showContent(_ visible: Bool, duration: TimeInterval = 0) {
        let contentAlpha: CGFloat = visible ? 1 : 0
        let glyphAlpha: CGFloat = visible ? 0 : 1
        if duration == 0 {
            contentView?.alphaValue = contentAlpha
            glyph.alphaValue = glyphAlpha
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            contentView?.animator().alphaValue = contentAlpha
            glyph.animator().alphaValue = glyphAlpha
        }
    }
}

private struct MeasuredActivityContent: View {
    let content: ShortcutPanel
    let onSize: (CGSize) -> Void
    let onMainColumnHeight: (CGFloat) -> Void

    var body: some View {
        content.fixedSize(horizontal: true, vertical: true)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: ActivityContentSize.self, value: proxy.size)
                }
            }
            .onPreferenceChange(ActivityContentSize.self, perform: onSize)
            .onPreferenceChange(MainColumnHeight.self, perform: onMainColumnHeight)
    }
}

private struct ActivityContentSize: PreferenceKey {
    static let defaultValue = CGSize.zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}
