import AppKit
import SwiftUI

/// Sample readings drawn with the real strip renderer, so each choice looks like the menu bar will.
@MainActor
enum MenuBarStylePreview {
    private static let provider = Provider(id: "preview", kind: .claude, accountLabel: "")

    static func image(style: MenuBarStyle, appearance: MenuBarAppearance) -> NSImage? {
        var session = MenuBarContent.Item(id: "preview.session", provider: provider, label: "Session", value: "42%")
        session.fraction = 0.42
        session.pace = 0.55
        var weekly = MenuBarContent.Item(id: "preview.weekly", provider: provider, label: "Weekly", value: "68%")
        weekly.fraction = 0.68
        weekly.pace = 0.5
        weekly.isWeekly = true
        var shown = appearance
        shown.style = style
        shown.providerStyles = [:]
        shown.background = .whenOpen
        shown.iconScale = 1
        let content = MenuBarContent(items: [session, weekly], appearance: shown)
        return MenuBarStripRenderer.image(for: content)
    }
}

/// A grid of the styles, each with its preview. `inherited` adds a "Same as Above" choice.
struct MenuBarStyleGrid: View {
    @Binding var selection: MenuBarStyle?
    let appearance: MenuBarAppearance
    var allowsInherited = false

    private static let columnCount = 2
    private var cells: [MenuBarStyle?] { (allowsInherited ? [nil] : []) + MenuBarStyle.allCases.map(Optional.some) }

    /// A plain grid, not a lazy one, so it collapses with its section instead of hanging in place.
    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, to: cells.count, by: Self.columnCount)), id: \.self) { start in
                GridRow {
                    ForEach(0..<Self.columnCount, id: \.self) { offset in
                        if start + offset < cells.count { cell(for: cells[start + offset]) } else { Color.clear }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(for style: MenuBarStyle?) -> some View {
        if let style {
            cell(style, title: LocalizedStringKey(style.label)) {
                if let image = MenuBarStylePreview.image(style: style, appearance: appearance) {
                    Image(nsImage: image).renderingMode(image.isTemplate ? .template : .original)
                }
            }
        } else {
            cell(nil, title: "Same as Above") { Image(systemName: "arrow.uturn.backward").foregroundStyle(.secondary) }
        }
    }

    private func cell<Preview: View>(_ style: MenuBarStyle?, title: LocalizedStringKey,
                                     @ViewBuilder preview: () -> Preview) -> some View {
        let isSelected = selection == style
        return Button { selection = style } label: {
            VStack(spacing: 6) {
                preview().frame(height: 30)
                Text(title).font(.caption).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One provider's row: its current style as a thumbnail, with the grid opening in place.
struct MenuBarProviderStyleRow: View {
    let kind: ProviderKind
    @Binding var selection: MenuBarStyle?
    let appearance: MenuBarAppearance
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProviderIcon(id: kind.rawValue, side: 16, inset: 0.04)
                Text(kind.displayName)
                Spacer()
                if let image = MenuBarStylePreview.image(style: selection ?? appearance.style, appearance: appearance) {
                    Image(nsImage: image).renderingMode(image.isTemplate ? .template : .original)
                }
                Text(selection.map { LocalizedStringKey($0.label) } ?? "Same as Above").foregroundStyle(.secondary)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(Motion.spring) { isOpen.toggle() } }
            .accessibilityAddTraits(.isButton)
            if isOpen {
                MenuBarStyleGrid(selection: $selection, appearance: appearance, allowsInherited: true)
                    .padding(.bottom, 4)
                    .transition(.opacity)
            }
        }
    }
}
