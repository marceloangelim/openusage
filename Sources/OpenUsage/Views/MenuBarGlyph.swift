import SwiftUI

/// A bar or ring for one or two readings of an account. In the template strip everything is ink;
/// with color on, the fill takes the reading's severity color.
struct MenuBarGlyph: View {
    let items: [MenuBarContent.Item]
    let style: MenuBarStyle
    let ink: Color
    let usesColor: Bool
    let showsPace: Bool
    var swapsPair = false
    var corners = MenuBarBarCorners.soft
    var accent: MenuBarAccent?

    private static let barWidth: CGFloat = 30
    private static let trackOpacity = 0.28

    static func color(for severity: WidgetData.MeterSeverity) -> Color {
        switch severity {
        case .normal: Color(red: 0.20, green: 0.78, blue: 0.35)
        case .warning: Color(red: 1.0, green: 0.62, blue: 0.04)
        case .critical: Color(red: 1.0, green: 0.27, blue: 0.23)
        }
    }

    var body: some View {
        switch style {
        case .text:
            EmptyView()
        case .barSingle:
            bar(items[0], height: 8, overhang: 3)
        case .barLabeled:
            VStack(spacing: 2) {
                bar(items[0], height: 5, overhang: 2)
                Text(shortName(items[0].label))
                    .font(.system(size: 7, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: MenuBarStripLayout.glyphWidth(of: .barLabeled))
            }
        case .barDouble:
            VStack(spacing: 2) {
                ForEach(ordered.prefix(2)) { bar($0, height: 5, overhang: 1.5) }
            }
        case .barVertical:
            HStack(alignment: .top, spacing: 4) {
                ForEach(ordered.prefix(2)) { item in
                    VStack(spacing: 0) {
                        verticalBar(item)
                        Text(initial(item.label))
                            .font(.system(size: 7, weight: .semibold))
                            .frame(width: Self.verticalWidth)
                    }
                }
            }
        case .gauge:
            gauge(items[0])
        case .ringSingle:
            ring(items[0], diameter: 20, lineWidth: 2.9)
        case .ringDouble:
            ZStack {
                ring(ordered[0], diameter: 27, lineWidth: 2.2)
                if ordered.count > 1 { ring(ordered[1], diameter: 27 - 2 * (2.2 + 2.6), lineWidth: 2.0) }
            }
            .frame(width: 27, height: 27)
        }
    }

    /// Outer ring and top bar first, unless the pair is swapped.
    private var ordered: [MenuBarContent.Item] { swapsPair ? Array(items.reversed()) : items }

    private static let weeklyBlue = Color(red: 0.25, green: 0.52, blue: 1.0)

    /// Single rings tell the weekly window apart by color: blue while healthy, the usual warning colors when low.
    private func fill(_ item: MenuBarContent.Item) -> Color {
        guard usesColor else { return ink }
        if item.severity == .normal, let accent { return accent.color(ink: ink) }
        if style == .ringSingle, item.severity == .normal, item.isWeekly { return Self.weeklyBlue }
        return Self.color(for: item.severity)
    }

    private static let verticalWidth: CGFloat = 7
    private static let verticalHeight: CGFloat = 15

    /// The first letter of the window's name, so S and W tell Session from Weekly.
    private func initial(_ title: String) -> String {
        title.first.map { String($0).uppercased() } ?? ""
    }

    /// Fills from the bottom; the pace tick crosses it sideways.
    private func verticalBar(_ item: MenuBarContent.Item) -> some View {
        let fraction = min(max(item.fraction ?? 0, 0), 1)
        let width = Self.verticalWidth, height = Self.verticalHeight
        // Never fully round: a pill would blur where the fill ends.
        let radius = MenuBarBarCorners.soft.radius(for: width)
        return ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(ink.opacity(Self.trackOpacity))
            if fraction > 0 {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill(item))
                    .frame(height: max(radius * 2, height * fraction))
            }
        }
        .frame(width: width, height: height)
        .overlay {
            if showsPace, let pace = item.pace {
                ZStack {
                    Rectangle().frame(width: width + 1.5, height: 1.2).blendMode(.destinationOut)
                    Rectangle().fill(ink.opacity(0.8)).frame(width: width + 1.5, height: 0.5)
                }
                .offset(y: height * (0.5 - min(max(pace, 0), 1)))
            }
        }
        .compositingGroup()
    }

    private func shortName(_ title: String) -> String {
        title.split(separator: " ").first.map(String.init) ?? title
    }

    private func bar(_ item: MenuBarContent.Item, height: CGFloat, overhang: CGFloat) -> some View {
        let fraction = min(max(item.fraction ?? 0, 0), 1)
        let radius = corners.radius(for: height)
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(ink.opacity(Self.trackOpacity))
            if fraction > 0 {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill(item))
                    .frame(width: max(radius * 2, Self.barWidth * fraction))
            }
        }
        .frame(width: Self.barWidth, height: height)
        .overlay {
            if showsPace, let pace = item.pace {
                paceTick(length: height + overhang)
                    .offset(x: Self.barWidth * (min(max(pace, 0), 1) - 0.5))
            }
        }
        .compositingGroup()
    }

    /// A half ring drawn with a thin stroke, filled from the left.
    private func gauge(_ item: MenuBarContent.Item) -> some View {
        let fraction = min(max(item.fraction ?? 0, 0), 1)
        let lineWidth: CGFloat = 2.2
        let radius = (MenuBarStripLayout.glyphWidth(of: .gauge) - lineWidth) / 2
        let center = CGPoint(x: radius + lineWidth / 2, y: radius + lineWidth / 2)
        func arc(_ amount: Double) -> Path {
            Path { $0.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(180 + 180 * amount), clockwise: false) }
        }
        let pace = min(max(item.pace ?? 0, 0), 1)
        let angle = Angle.degrees(180 + 180 * pace).radians
        return ZStack {
            arc(1).stroke(ink.opacity(Self.trackOpacity), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            if fraction > 0 { arc(fraction).stroke(fill(item), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)) }
            if showsPace, item.pace != nil {
                ZStack {
                    Rectangle().frame(width: 1.2, height: lineWidth + 1).blendMode(.destinationOut)
                    Rectangle().fill(ink.opacity(0.85)).frame(width: 0.5, height: lineWidth + 1)
                }
                    .rotationEffect(.degrees(180 * pace - 90))
                    .position(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
        }
        .frame(width: radius * 2 + lineWidth, height: radius + lineWidth)
        .compositingGroup()
        .overlay {
            Text(item.value)
                .font(.system(size: 8, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: radius * 1.5)
                .position(x: center.x, y: center.y - 2.5)
        }
    }

    private func ring(_ item: MenuBarContent.Item, diameter: CGFloat, lineWidth: CGFloat) -> some View {
        let fraction = min(max(item.fraction ?? 0, 0), 1)
        return ZStack {
            Circle().stroke(ink.opacity(Self.trackOpacity), lineWidth: lineWidth)
            if fraction > 0 {
                Circle().trim(from: 0, to: fraction)
                    .stroke(fill(item), style: StrokeStyle(lineWidth: lineWidth))
                    .rotationEffect(.degrees(-90))
            }
            if showsPace, let pace = item.pace {
                paceTick(length: lineWidth + 1.5)
                    .offset(y: -(diameter - lineWidth) / 2)
                    .rotationEffect(.degrees(min(max(pace, 0), 1) * 360))
            }
        }
        .frame(width: diameter - lineWidth, height: diameter - lineWidth)
        .frame(width: diameter, height: diameter)
        .compositingGroup()
    }

    /// A thin vertical tick with a gap cut around it, so it reads over the fill as well as the track.
    private func paceTick(length: CGFloat) -> some View {
        ZStack {
            Rectangle().frame(width: 2, height: length).blendMode(.destinationOut)
            Rectangle().fill(ink).frame(width: 0.75, height: length)
        }
    }
}
