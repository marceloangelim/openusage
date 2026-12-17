import AppKit
import SwiftUI

/// One provider's accent: a round swatch, with the colors opening in place. They open inline, not
/// in a popover or the system color panel, because the settings live in a panel that closes when
/// another window takes focus.
struct MenuBarProviderAccentRow: View {
    let kind: ProviderKind
    @Binding var appearance: MenuBarAppearance
    @State private var isOpen = false

    private var accent: MenuBarAccent? { appearance.providerAccents[kind.rawValue] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProviderIcon(id: kind.rawValue, side: 16, inset: 0.04)
                Text(kind.displayName)
                Spacer()
                if accent != nil {
                    Button { appearance.setAccent(nil, for: kind) } label: {
                        Image(systemName: "arrow.uturn.backward").foregroundStyle(.secondary).padding(4).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(String(localized: "Back to Default"))
                    .accessibilityLabel(String(localized: "Back to Default"))
                }
                Swatch(accent: accent ?? MenuBarAccent.defaultGreen, diameter: 20)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(Motion.spring) { isOpen.toggle() } }
            .accessibilityAddTraits(.isButton)
            if isOpen {
                MenuBarAccentChoices(kind: kind, appearance: $appearance)
                    .transition(.opacity)
            }
        }
    }
}

struct MenuBarAccentChoices: View {
    let kind: ProviderKind
    @Binding var appearance: MenuBarAppearance
    @State private var showsWheel = false
    @State private var lastCustom: MenuBarAccent?
    @State private var wheelSession = 0

    private static let perRow = 7

    private var selection: MenuBarAccent? { appearance.providerAccents[kind.rawValue] }

    private enum Slot: Hashable {
        case standard
        case swatch(MenuBarAccent, String, removable: Bool)
        case wheel
    }

    private var slots: [Slot] {
        [.standard]
            + MenuBarAccent.swatches.map { .swatch($0.accent, $0.name, removable: false) }
            + appearance.customAccents.map { .swatch($0, String(localized: "Custom"), removable: true) }
            + [.wheel]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let suggestion = MenuBarAccent.suggestion(for: kind) {
                Text("Suggested").font(.caption).foregroundStyle(.secondary)
                choice(suggestion, name: String(localized: "Suggested"), removable: false)
            }
            Text("Colors").font(.caption).foregroundStyle(.secondary)
            // A plain grid, not a lazy one, so it collapses with its section.
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: slots.count, by: Self.perRow)), id: \.self) { start in
                    GridRow {
                        ForEach(Array(slots[start..<min(start + Self.perRow, slots.count)]), id: \.self) { slot in
                            view(for: slot)
                        }
                    }
                }
            }
            if showsWheel {
                ColorWheelPicker(start: lastCustom) { color in
                    guard let accent = MenuBarAccent.from(color) else { return }
                    appearance.rememberCustom(accent, replacing: lastCustom)
                    appearance.setAccent(accent, for: kind)
                    lastCustom = accent
                }
                .id(wheelSession)
                .transition(.opacity)
            }
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func view(for slot: Slot) -> some View {
        switch slot {
        case .standard:
            // The default green the strip uses when no accent is set.
            Button { appearance.setAccent(nil, for: kind) } label: {
                Swatch(accent: MenuBarAccent.defaultGreen, diameter: 24)
                    .overlay(Image(systemName: "arrow.uturn.backward").font(.system(size: 10, weight: .bold)).foregroundStyle(.white))
                    .overlay { if selection == nil { Circle().strokeBorder(Color.primary, lineWidth: 2).padding(-3) } }
                    .padding(3)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "Default"))
            .accessibilityLabel(String(localized: "Default"))
        case .swatch(let accent, let name, let removable):
            choice(accent, name: name, removable: removable)
        case .wheel:
            Button {
                lastCustom = nil
                wheelSession += 1
                withAnimation(Motion.spring) { showsWheel.toggle() }
            } label: {
                Circle()
                    .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .overlay(Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: 12)))
                    .overlay(Circle().strokeBorder(Color.primary.opacity(showsWheel ? 0.9 : 0.18), lineWidth: showsWheel ? 2 : 1))
                    .frame(width: 24, height: 24)
                    .padding(3)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "Custom"))
            .accessibilityLabel(String(localized: "Custom"))
        }
    }

    private func choice(_ accent: MenuBarAccent, name: String, removable: Bool) -> some View {
        Button {
            appearance.setAccent(accent, for: kind)
            // A custom color opens the wheel on itself, so it can be changed in place.
            if removable {
                lastCustom = accent
                wheelSession += 1
                withAnimation(Motion.spring) { showsWheel = true }
            }
        } label: {
            Swatch(accent: accent, diameter: 24)
                .overlay {
                    if selection == accent { Circle().strokeBorder(Color.primary, lineWidth: 2).padding(-3) }
                }
                .padding(3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .contextMenu {
            if removable {
                Button("Remove", role: .destructive) { appearance.customAccents.removeAll { $0 == accent } }
            }
        }
    }
}

/// A hue and saturation wheel with a brightness slider, drawn here so no other window opens.
struct ColorWheelPicker: View {
    let onPick: (Color) -> Void
    @State private var hue: Double
    @State private var saturation: Double
    @State private var brightness: Double

    /// Starts on `start`'s color, or on white for a new one.
    init(start: MenuBarAccent?, onPick: @escaping (Color) -> Void) {
        self.onPick = onPick
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 1
        if let start, let rgb = NSColor(start.color(ink: .primary)).usingColorSpace(.sRGB) {
            rgb.getHue(&h, saturation: &s, brightness: &b, alpha: nil)
        }
        _hue = State(initialValue: Double(h))
        _saturation = State(initialValue: Double(s))
        _brightness = State(initialValue: max(Double(b), 0.2))
    }

    private let diameter: CGFloat = 132

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(AngularGradient(
                    colors: stride(from: 0.0, through: 1.0, by: 0.1).map { Color(hue: $0, saturation: 1, brightness: 1) },
                    center: .center, angle: .degrees(-90)))
                Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: diameter / 2))
                Circle().fill(Color.black.opacity(1 - brightness))
                Circle()
                    .fill(Color(hue: hue, saturation: saturation, brightness: brightness))
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                    .overlay(Circle().strokeBorder(.black.opacity(0.3), lineWidth: 0.5).padding(-1))
                    .frame(width: 16, height: 16)
                    .offset(knobOffset)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { move(to: $0.location) })
            Slider(value: Binding(get: { brightness }, set: { brightness = $0; pick() }), in: 0.2...1)
                .frame(width: diameter)
        }
        .frame(maxWidth: .infinity)
    }

    private var knobOffset: CGSize {
        let angle = (hue * 2 * .pi) - .pi / 2
        let radius = saturation * Double(diameter) / 2
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius)
    }

    private func move(to point: CGPoint) {
        let dx = Double(point.x - diameter / 2), dy = Double(point.y - diameter / 2)
        let radius = Double(diameter) / 2
        saturation = min(sqrt(dx * dx + dy * dy) / radius, 1)
        var angle = atan2(dy, dx) + .pi / 2
        if angle < 0 { angle += 2 * .pi }
        hue = angle / (2 * .pi)
        pick()
    }

    private func pick() { onPick(Color(hue: hue, saturation: saturation, brightness: brightness)) }
}

/// A filled circle in the accent.
private struct Swatch: View {
    let accent: MenuBarAccent
    let diameter: CGFloat

    var body: some View {
        Circle().fill(accent.color(ink: .primary))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
            .frame(width: diameter, height: diameter)
    }
}

extension MenuBarAccent {
    static func from(_ color: Color) -> MenuBarAccent? {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        let value = (UInt32((rgb.redComponent * 255).rounded()) << 16)
            | (UInt32((rgb.greenComponent * 255).rounded()) << 8)
            | UInt32((rgb.blueComponent * 255).rounded())
        return .rgb(value)
    }
}
