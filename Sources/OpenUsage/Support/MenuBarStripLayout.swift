import AppKit

/// Each account has one mark. Read down each pair, then across to the next column.
/// An unpaired last reading gets the larger type.
@MainActor
enum MenuBarStripLayout {
    typealias Item = MenuBarContent.Item
    static let markSize: CGFloat = 16
    static let markGap: CGFloat = 4

    struct Column: Identifiable {
        let items: [Item]
        let mark: Provider?
        let gap: CGFloat
        let font: NSFont
        let width: CGFloat
        var style: MenuBarStyle = .text
        var showsPace = false
        var usesColor = false
        var iconScale = 1.0
        var swapsPair = false
        var barCorners = MenuBarBarCorners.soft
        var accent: MenuBarAccent?

        var id: String { items[0].id }

        func hasSameAppearance(as other: Column) -> Bool {
            mark?.icon == other.mark?.icon && mark?.badge == other.mark?.badge &&
                iconScale == other.iconScale && swapsPair == other.swapsPair && barCorners == other.barCorners && accent == other.accent && style == other.style && showsPace == other.showsPace && usesColor == other.usesColor &&
                items.elementsEqual(other.items) {
                    $0.value == $1.value && $0.severity == $1.severity && $0.isWeekly == $1.isWeekly && $0.resetLabel == $1.resetLabel &&
                        Self.percent($0.fraction) == Self.percent($1.fraction) && Self.percent($0.pace) == Self.percent($1.pace)
                }
        }

        /// A whole percent is finer than a bar or ring can show.
        private static func percent(_ share: Double?) -> Int? { share.map { Int(($0 * 100).rounded()) } }

        @MainActor var totalWidth: CGFloat {
            if style.isRing { return gap + width + AccountBadge.overhang(for: items[0].provider.badge).width }
            guard let mark else { return gap + width }
            let badge = AccountBadge.overhang(for: mark.badge).width
            return gap + markSize + badge + markGap + width
        }
    }

    static func availableWidth(window: CGRect?, screen: CGRect?, rightOfNotch: CGRect?) -> CGFloat? {
        guard let window, let screen, !window.intersection(screen).isEmpty,
              window.maxY > screen.maxY - window.height else { return nil }
        return availableWidth(rightEdge: window.maxX, screen: screen, rightOfNotch: rightOfNotch)
    }

    /// A status item grows left from its right edge. Allow for the button's side margins
    /// and a small gap before the notch.
    static func availableWidth(rightEdge: CGFloat, screen: CGRect, rightOfNotch: CGRect?) -> CGFloat {
        let area = rightOfNotch ?? screen
        return max(0, min(rightEdge, area.maxX) - area.minX - 24)
    }

    static func glyphWidth(of style: MenuBarStyle) -> CGFloat {
        switch style {
        case .text: 0
        case .barSingle, .barDouble: 30
        case .barLabeled: 30
        case .barVertical: 18
        case .gauge: 26
        case .ringSingle: 20
        case .ringDouble: 27
        }
    }

    private static func column(
        _ items: [Item], mark: Provider?, gap: CGFloat, style: MenuBarStyle = .text, appearance: MenuBarAppearance = .init()
    ) -> Column {
        if style.isGlyph {
            return Column(items: items, mark: mark, gap: gap, font: .monospacedDigitSystemFont(ofSize: 9, weight: .semibold),
                          width: glyphWidth(of: style), style: style,
                          showsPace: appearance.showsPace, usesColor: appearance.usesColor, iconScale: appearance.iconScale,
                          swapsPair: appearance.swapsPair, barCorners: appearance.barCorners,
                          accent: appearance.usesProviderAccents ? appearance.providerAccents[items[0].provider.kind.rawValue] : nil)
        }
        let font: NSFont = items.count == 1
            ? .monospacedDigitSystemFont(ofSize: 12, weight: .bold)
            : .monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
        let width = items.reduce(CGFloat.zero) { width, item in
            return max(width, ceil((item.value as NSString).size(withAttributes: [.font: font]).width))
        }
        return Column(items: items, mark: mark, gap: gap, font: font, width: width, usesColor: appearance.usesColor, iconScale: appearance.iconScale,
                          swapsPair: appearance.swapsPair, barCorners: appearance.barCorners,
                          accent: appearance.usesProviderAccents ? appearance.providerAccents[items[0].provider.kind.rawValue] : nil)
    }

    static func columns(for content: MenuBarContent) -> [Column] {
        let items = content.items
        let width = content.availableWidth
        var columns: [Column] = []
        var used: CGFloat = content.updateAvailable ? markSize : 0
        var index = 0
        while index < items.count {
            let first = items[index]
            let sameAccount = index > 0 && items[index - 1].provider.id == first.provider.id
            let mark = sameAccount ? nil : first.provider
            let gap: CGFloat = used == 0 ? 0 : (sameAccount ? 5 : 11)
            // A pair can be narrower than its first value alone. Try the pair first.
            let hasPartner = index + 1 < items.count && items[index + 1].provider.id == first.provider.id
            // A reading without a cap has nothing to fill, so it stays text.
            let style: MenuBarStyle = first.fraction == nil ? .text : content.appearance.style(for: first.provider.kind)
            // A double glyph takes a pair of capped readings; a single one takes each reading alone.
            let pairs = style.isGlyph ? style.isDouble && items.indices.contains(index + 1) && items[index + 1].fraction != nil : true
            let values = hasPartner && pairs ? [first, items[index + 1]] : [first]
            var next = column(values, mark: mark, gap: gap, style: style, appearance: content.appearance)
            if values.count == 2 && used + next.totalWidth > width {
                next = column([first], mark: mark, gap: gap, style: style, appearance: content.appearance)
            }
            guard used + next.totalWidth <= width else { break }
            columns.append(next)
            used += next.totalWidth
            index += next.items.count
            if next.items.count < values.count { break }
        }
        return columns
    }
}
