import Foundation
import SwiftUI

/// How a menu bar reading is drawn. Bars and rings are filled from the same limit the row shows.
enum MenuBarStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case text
    case barSingle
    case barDouble
    case barLabeled
    case barVertical
    case gauge
    case ringSingle
    case ringDouble

    var label: String {
        switch self {
        case .text: String(localized: "Text")
        case .barSingle: String(localized: "Single Bar")
        case .barDouble: String(localized: "Double Bar")
        case .barLabeled: String(localized: "Single Bar with Name")
        case .barVertical: String(localized: "Vertical Bars")
        case .gauge: String(localized: "Half Ring")
        case .ringSingle: String(localized: "Single Ring")
        case .ringDouble: String(localized: "Double Ring")
        }
    }

    /// A ring carries the provider's mark in its center instead of beside it.
    var isRing: Bool { self == .ringSingle || self == .ringDouble }

    var isGlyph: Bool { self != .text }

    /// Two readings of one account share a glyph.
    var isDouble: Bool { self == .barDouble || self == .barVertical || self == .ringDouble }
}

/// How round the ends of a bar are.
enum MenuBarBarCorners: String, Codable, CaseIterable, Hashable, Sendable {
    case soft
    case round

    var label: String {
        switch self {
        case .soft: String(localized: "Soft")
        case .round: String(localized: "Round")
        }
    }

    /// `soft` keeps a small fixed radius (1.2 pt) so a bar is not flat; `round` is fully rounded.
    func radius(for thickness: CGFloat) -> CGFloat {
        switch self {
        case .soft: min(1.2, thickness / 2)
        case .round: thickness / 2
        }
    }
}

/// A provider's accent color on the strip: a fixed color, or the strip's own ink (black or white).
enum MenuBarAccent: Codable, Equatable, Hashable, Sendable {
    case neutral
    case rgb(UInt32)

    /// `neutral` or `#RRGGBB`.
    init?(_ string: String) {
        if string == "neutral" { self = .neutral; return }
        guard string.hasPrefix("#"), string.count == 7, let value = UInt32(string.dropFirst(), radix: 16) else { return nil }
        self = .rgb(value)
    }

    var string: String {
        switch self {
        case .neutral: "neutral"
        case .rgb(let value): "#" + String(format: "%06X", value)
        }
    }

    init(from decoder: Decoder) throws {
        let string = try decoder.singleValueContainer().decode(String.self)
        guard let accent = MenuBarAccent(string) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown accent"))
        }
        self = accent
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(string)
    }

    func color(ink: Color) -> Color {
        switch self {
        case .neutral: ink
        case .rgb(let value):
            Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
        }
    }

    struct Swatch: Identifiable, Sendable {
        let name: String
        let accent: MenuBarAccent
        var id: String { accent.string }
    }

    /// Colors offered when picking one. They stay clear of the warning orange and critical red where they can.
    static var swatches: [Swatch] { [
        Swatch(name: String(localized: "Orange"), accent: .rgb(0xE8743B)),
        Swatch(name: String(localized: "Yellow"), accent: .rgb(0xFACC15)),
        Swatch(name: String(localized: "Lime"), accent: .rgb(0xA3E635)),
        Swatch(name: String(localized: "Green"), accent: .rgb(0x34C759)),
        Swatch(name: String(localized: "Teal"), accent: .rgb(0x14B8A6)),
        Swatch(name: String(localized: "Blue"), accent: .rgb(0x3B82F6)),
        Swatch(name: String(localized: "Purple"), accent: .rgb(0x8B5CF6)),
        Swatch(name: String(localized: "Pink"), accent: .rgb(0xEC4899)),
        Swatch(name: String(localized: "Neutral"), accent: .neutral),
    ] }

    /// The green healthy readings use when no accent is set.
    static let defaultGreen = MenuBarAccent.rgb(0x33C759)

    /// A starting point per provider, taken from its brand.
    static func suggestion(for kind: ProviderKind) -> MenuBarAccent? {
        switch kind {
        case .claude: .rgb(0xE8743B)
        case .codex: .rgb(0x3B82F6)
        case .opencodeGo, .cursor: .neutral
        case .openrouter: .rgb(0xA3E635)
        default: nil
        }
    }
}

/// When the pill behind the menu bar strip shows.
enum MenuBarBackground: String, Codable, CaseIterable, Hashable, Sendable {
    case whenOpen
    case always

    var label: String {
        switch self {
        case .always: String(localized: "Always")
        case .whenOpen: String(localized: "When Open")
        }
    }
}

enum MenuBarBackdropMaterial: String, Codable, CaseIterable, Hashable, Sendable {
    case solid
    case blur

    var label: String {
        switch self {
        case .solid: String(localized: "Translucent")
        case .blur: String(localized: "Blur")
        }
    }
}

struct MenuBarAppearance: Codable, Equatable, Sendable {
    var style: MenuBarStyle = .text
    /// `ProviderKind.rawValue` to the style that provider uses instead of `style`.
    var providerStyles: [String: MenuBarStyle] = [:]
    var showsPace = true
    var usesColor = false
    var background: MenuBarBackground = .whenOpen
    var backdropMaterial: MenuBarBackdropMaterial = .blur
    /// In a double glyph, the first reading goes inside (rings) or below (bars) instead of outside or above.
    /// `ProviderKind.rawValue` to the accent that provider's healthy readings use instead of green.
    var providerAccents: [String: MenuBarAccent] = [:]
    /// Off ignores the provider colors without forgetting them.
    var usesProviderAccents = true
    /// Colors the user added with the color wheel, offered next to the built-in swatches.
    var customAccents: [MenuBarAccent] = []
    static let customAccentLimit = 6
    var swapsPair = false
    var barCorners: MenuBarBarCorners = .soft
    /// How much of its natural size the strip is drawn at.
    var iconScale = 1.0

    static let iconScaleRange = 0.6...1.0

    init() {}

    /// Unknown or missing values fall back to the defaults, so a layout saved by another version still loads.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        style = (try? container.decodeIfPresent(MenuBarStyle.self, forKey: .style)) ?? .text
        let saved = (try? container.decodeIfPresent([String: String].self, forKey: .providerStyles)) ?? [:]
        providerStyles = saved.compactMapValues(MenuBarStyle.init(rawValue:))
        let accents = (try? container.decodeIfPresent([String: String].self, forKey: .providerAccents)) ?? [:]
        providerAccents = accents.compactMapValues(MenuBarAccent.init)
        let customs = (try? container.decodeIfPresent([String].self, forKey: .customAccents)) ?? []
        customAccents = Array(customs.compactMap(MenuBarAccent.init).prefix(Self.customAccentLimit))
        usesProviderAccents = (try? container.decodeIfPresent(Bool.self, forKey: .usesProviderAccents)) ?? true
        showsPace = (try? container.decodeIfPresent(Bool.self, forKey: .showsPace)) ?? true
        usesColor = (try? container.decodeIfPresent(Bool.self, forKey: .usesColor)) ?? false
        background = (try? container.decodeIfPresent(MenuBarBackground.self, forKey: .background)) ?? .whenOpen
        backdropMaterial = (try? container.decodeIfPresent(MenuBarBackdropMaterial.self, forKey: .backdropMaterial)) ?? .blur
        swapsPair = (try? container.decodeIfPresent(Bool.self, forKey: .swapsPair)) ?? false
        barCorners = (try? container.decodeIfPresent(MenuBarBarCorners.self, forKey: .barCorners)) ?? .soft
        let scale = (try? container.decodeIfPresent(Double.self, forKey: .iconScale)) ?? 1
        iconScale = min(max(scale, Self.iconScaleRange.lowerBound), Self.iconScaleRange.upperBound)
    }

    /// Picking a color also turns Color on, since a fixed accent only shows in a colored strip.
    mutating func setAccent(_ accent: MenuBarAccent?, for kind: ProviderKind) {
        providerAccents[kind.rawValue] = accent
        if accent != nil { usesColor = true; usesProviderAccents = true }
    }

    /// Keeps a wheel color in the palette. While one is being adjusted it replaces the color it
    /// started from; once the palette is full the oldest one makes room.
    mutating func rememberCustom(_ accent: MenuBarAccent, replacing old: MenuBarAccent?) {
        if let old, let index = customAccents.firstIndex(of: old) {
            customAccents[index] = accent
        } else if !customAccents.contains(accent) {
            customAccents.append(accent)
            if customAccents.count > Self.customAccentLimit { customAccents.removeFirst() }
        }
    }

    /// Whether any provider draws a bar or ring. Only then does the pill replace the system highlight.
    var usesGlyphs: Bool { style.isGlyph || providerStyles.values.contains { $0.isGlyph } }

    func style(for kind: ProviderKind) -> MenuBarStyle {
        providerStyles[kind.rawValue] ?? style
    }
}
