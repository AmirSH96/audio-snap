import ServiceManagement
import SwiftUI

/// The settings drawer. It slides out of the panel beside the device list, on the same glass,
/// so the panel and its settings read as one surface.
struct SettingsDrawer: View {
    let opensInWindow: Bool
    let loginStatus: SMAppService.Status
    let showsConfirmations: Bool
    let hasShortcutProblem: Bool
    let togglePresentation: () -> Void
    let toggleLogin: () -> Void
    let toggleConfirmations: () -> Void
    let retry: () -> Void
    let quit: () -> Void

    /// The drawer's width, which is also how far the panel grows when it opens.
    static let width: CGFloat = 244

    // The same grid as the device list: rows sit 8 pt inside the panel, so their radius is the
    // panel's 19 minus 8, and text lines up 16 pt in from the edge, under the header.
    private let inset: CGFloat = 8
    private let rowRadius: CGFloat = 11
    private let rowHeight: CGFloat = 32

    @State private var hoveredID: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Settings")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .frame(minHeight: 26)
                .padding(.horizontal, 16)
                .padding(.top, 10)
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
            .padding(inset)
        }
        .frame(width: Self.width, alignment: .leading)
    }

    /// A menu-style row: a mini switch when `isOn` is given, otherwise the row is the action.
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
        .background(RoundedRectangle(cornerRadius: rowRadius, style: .continuous)
            .fill(hovered ? Color.primary.opacity(0.08) : .clear))
        .onHover { inside in
            if inside { hoveredID = id } else if hoveredID == id { hoveredID = nil }
        }
    }
}
