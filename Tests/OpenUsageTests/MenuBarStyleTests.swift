import AppKit
import SwiftUI
import XCTest
@testable import OpenUsage

@MainActor
final class MenuBarStyleTests: XCTestCase {
    private let claude = Provider(id: "claude@1", kind: .claude, accountLabel: "Personal")
    private let chatGPT = Provider(id: "codex@1", kind: .codex, accountLabel: "ChatGPT")

    private func item(_ provider: Provider, _ title: String, fraction: Double?, pace: Double? = nil,
                      severity: WidgetData.MeterSeverity = .normal, weekly: Bool = false) -> MenuBarContent.Item {
        var item = MenuBarContent.Item(id: "\(provider.id).\(title)", provider: provider, label: title,
                                       value: fraction.map { "\(Int($0 * 100))%" } ?? "—")
        item.fraction = fraction
        item.pace = pace
        item.severity = severity
        item.isWeekly = weekly
        return item
    }

    private func content(_ items: [MenuBarContent.Item], _ appearance: MenuBarAppearance) -> MenuBarContent {
        MenuBarContent(items: items, appearance: appearance)
    }

    private func appearance(_ style: MenuBarStyle, pace: Bool = true, color: Bool = false) -> MenuBarAppearance {
        var appearance = MenuBarAppearance()
        appearance.style = style
        appearance.showsPace = pace
        appearance.usesColor = color
        return appearance
    }

    private var pair: [MenuBarContent.Item] {
        [item(claude, "Session", fraction: 0.4, pace: 0.5), item(claude, "Weekly", fraction: 0.7, pace: 0.3, severity: .warning, weekly: true)]
    }

    func testTextStaysTheDefaultAndLayoutIsUnchanged() {
        let columns = MenuBarStripLayout.columns(for: content(pair, MenuBarAppearance()))
        XCTAssertEqual(columns.count, 1)
        XCTAssertEqual(columns[0].style, .text)
        XCTAssertEqual(columns[0].items.count, 2)
    }

    func testDoubleStylesShareOneGlyphAndSingleStylesDoNot() {
        let double = MenuBarStripLayout.columns(for: content(pair, appearance(.ringDouble)))
        XCTAssertEqual(double.map(\.items.count), [2])
        XCTAssertEqual(double[0].width, MenuBarStripLayout.glyphWidth(of: .ringDouble))

        let single = MenuBarStripLayout.columns(for: content(pair, appearance(.barSingle)))
        XCTAssertEqual(single.map(\.items.count), [1, 1])
        XCTAssertEqual(single.compactMap(\.mark?.id), ["claude@1"])
    }

    func testAReadingWithoutACapStaysText() {
        let items = [item(claude, "Balance", fraction: nil)]
        let columns = MenuBarStripLayout.columns(for: content(items, appearance(.barSingle)))
        XCTAssertEqual(columns.map(\.style), [.text])
    }

    func testAProviderStyleOverridesTheDefaultForThatProviderOnly() {
        var appearance = appearance(.barSingle)
        appearance.providerStyles[ProviderKind.codex.rawValue] = .ringSingle
        let items = [item(claude, "Session", fraction: 0.2), item(chatGPT, "Session", fraction: 0.6)]
        let columns = MenuBarStripLayout.columns(for: content(items, appearance))
        XCTAssertEqual(columns.map(\.style), [.barSingle, .ringSingle])
    }

    func testColumnsDifferWhenOnlyTheStyleOrColorChanges() {
        let a = MenuBarStripLayout.columns(for: content(pair, appearance(.barDouble)))[0]
        XCTAssertFalse(a.hasSameAppearance(as: MenuBarStripLayout.columns(for: content(pair, appearance(.ringDouble)))[0]))
        XCTAssertFalse(a.hasSameAppearance(as: MenuBarStripLayout.columns(for: content(pair, appearance(.barDouble, color: true)))[0]))
        XCTAssertFalse(a.hasSameAppearance(as: MenuBarStripLayout.columns(for: content(pair, appearance(.barDouble, pace: false)))[0]))
        XCTAssertTrue(a.hasSameAppearance(as: MenuBarStripLayout.columns(for: content(pair, appearance(.barDouble)))[0]))
    }

    func testEveryStyleRendersAndOnlyColorLeavesTheTemplate() throws {
        for style in MenuBarStyle.allCases {
            let plain = try XCTUnwrap(MenuBarStripRenderer.image(for: content(pair, appearance(style))), "\(style)")
            XCTAssertTrue(plain.isTemplate, "\(style)")
            XCTAssertGreaterThan(plain.size.width, 0)
            let colored = try XCTUnwrap(MenuBarStripRenderer.image(for: content(pair, appearance(style, color: true))), "\(style)")
            XCTAssertFalse(colored.isTemplate, "\(style)")
            XCTAssertEqual(colored.accessibilityDescription, plain.accessibilityDescription)
        }
    }

    func testBuilderFillsFractionSeverityAndPaceForACappedReading() {
        var data = WidgetData(title: "Session", kind: .percent, used: 25, limit: 100)
        data.resetsAt = Date(timeIntervalSince1970: 1_000_000 + 3 * 3600)
        data.periodDurationMs = 5 * 3600 * 1000
        data.showsPaceMarks = false
        let account = DashboardAccount(claude, data)
        let now = Date(timeIntervalSince1970: 1_000_000)
        let items = MenuBarContentBuilder.items(accounts: [account], selected: [account.lines[0].id], now: now)
        XCTAssertEqual(items[0].fraction, 0.25)
        XCTAssertEqual(try XCTUnwrap(items[0].pace), 0.4, accuracy: 0.001)
        XCTAssertEqual(items[0].severity, .normal)
    }

    func testAUsedUpWindowShowsDaysThenHoursThenMinutesUntilItRenews() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func label(_ seconds: TimeInterval) -> String {
            MenuBarContentBuilder.shortCountdown(to: now.addingTimeInterval(seconds), now: now)
        }
        XCTAssertEqual(label(2 * 86_400 + 5 * 3_600), "2d")
        XCTAssertEqual(label(5 * 3_600 + 600), "5h")
        XCTAssertEqual(label(40 * 60), "40m")
        XCTAssertEqual(label(5), "1m")
    }

    func testAUsedUpReadingShowsItsRenewalInTheRingAndASpentFlagFromTheBuilder() {
        var data = WidgetData(title: "Session", kind: .percent, used: 100, limit: 100)
        let now = Date(timeIntervalSince1970: 1_000_000)
        data.resetsAt = now.addingTimeInterval(3 * 3_600 + 60)
        let account = DashboardAccount(claude, data)
        let items = MenuBarContentBuilder.items(accounts: [account], selected: [account.lines[0].id], now: now)
        XCTAssertEqual(items[0].resetLabel, "3h")
    }

    func testIconScaleShrinksTheImageWithinTheAllowedRange() throws {
        let full = try XCTUnwrap(MenuBarStripRenderer.image(for: content(pair, appearance(.barDouble))))
        var small = appearance(.barDouble)
        small.iconScale = 0.7
        let shrunk = try XCTUnwrap(MenuBarStripRenderer.image(for: content(pair, small)))
        XCTAssertEqual(shrunk.size.width, full.size.width * 0.7, accuracy: 0.01)
        XCTAssertEqual(shrunk.size.height, full.size.height * 0.7, accuracy: 0.01)

        let decoded = try JSONDecoder().decode(MenuBarAppearance.self, from: Data(#"{"iconScale":0.1,"background":"whenOpen","backdropMaterial":"solid"}"#.utf8))
        XCTAssertEqual(decoded.iconScale, MenuBarAppearance.iconScaleRange.lowerBound)
        XCTAssertEqual(decoded.background, .whenOpen)
        XCTAssertEqual(decoded.backdropMaterial, .solid)
        XCTAssertEqual(MenuBarAppearance().background, .whenOpen)
    }

    func testABalanceDrainsFromWhatItWasFilledTo() throws {
        let body = Data(#"{"data":{"total_credits":20,"total_usage":16}}"#.utf8)
        guard case .values(_, let values, _) = try XCTUnwrap(OpenRouterUsageMapper.creditsLines(body).first) else {
            return XCTFail("expected a balance")
        }
        XCTAssertEqual(values[0].number, 4)
        XCTAssertEqual(values[0].capacity, 20)

        var data = WidgetData(title: "Balance", kind: .dollars, used: 0, limit: nil)
        data.values = values
        let account = DashboardAccount(Provider(id: "openrouter@1", kind: .openrouter), data)
        let items = MenuBarContentBuilder.items(accounts: [account], selected: [account.lines[0].id])
        XCTAssertEqual(try XCTUnwrap(items[0].fraction), 0.2, accuracy: 0.0001)
        XCTAssertEqual(items[0].severity, .warning)
        XCTAssertNil(items[0].pace)
        // With a fill level the balance can be a ring; without one it stays text.
        let rings = MenuBarStripLayout.columns(for: content(items, appearance(.ringSingle)))
        XCTAssertEqual(rings.map(\.style), [.ringSingle])

        data.values[0].capacity = nil
        let plain = MenuBarContentBuilder.items(accounts: [DashboardAccount(Provider(id: "openrouter@1", kind: .openrouter), data)],
                                                selected: [account.lines[0].id])
        XCTAssertNil(plain[0].fraction)
    }

    func testSwappingAPairChangesHowItIsDrawnAndSaved() throws {
        var swapped = appearance(.ringDouble)
        swapped.swapsPair = true
        let a = MenuBarStripLayout.columns(for: content(pair, appearance(.ringDouble)))[0]
        let b = MenuBarStripLayout.columns(for: content(pair, swapped))[0]
        XCTAssertFalse(a.hasSameAppearance(as: b))
        XCTAssertTrue(b.swapsPair)
        let decoded = try JSONDecoder().decode(MenuBarAppearance.self, from: JSONEncoder().encode(swapped))
        XCTAssertTrue(decoded.swapsPair)
        XCTAssertFalse(MenuBarAppearance().swapsPair)
    }

    func testAppearanceSurvivesSavingAndAnOldLayoutStillLoads() throws {
        var appearance = appearance(.ringDouble, pace: false, color: true)
        appearance.providerStyles["claude"] = .barLabeled
        var state = LayoutState()
        state.menuBarAppearance = appearance
        let decoded = try JSONDecoder().decode(LayoutState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded.menuBarAppearance, appearance)

        let old = try JSONEncoder().encode(LayoutState())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: old) as? [String: Any])
        json.removeValue(forKey: "menuBarAppearance")
        let loaded = try JSONDecoder().decode(LayoutState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(loaded.menuBarAppearance)
    }

    func testUnknownSavedStylesFallBackInsteadOfDroppingTheLayout() throws {
        let json = #"{"style":"hologram","providerStyles":{"claude":"nope","codex":"barSingle"},"usesColor":true}"#
        let decoded = try JSONDecoder().decode(MenuBarAppearance.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.style, .text)
        XCTAssertEqual(decoded.providerStyles, ["codex": .barSingle])
        XCTAssertTrue(decoded.usesColor)
        XCTAssertTrue(decoded.showsPace)
    }

    func testBarCornersChangeTheDrawingAndSurviveDecoding() throws {
        var soft = appearance(.barDouble); soft.barCorners = .soft
        var round = soft; round.barCorners = .round
        let a = MenuBarStripLayout.columns(for: content(pair, soft))[0]
        let b = MenuBarStripLayout.columns(for: content(pair, round))[0]
        XCTAssertFalse(a.hasSameAppearance(as: b))
        XCTAssertEqual(MenuBarBarCorners.round.radius(for: 6), 3)
        XCTAssertLessThan(MenuBarBarCorners.soft.radius(for: 8), 2)
        let decoded = try JSONDecoder().decode(MenuBarAppearance.self, from: Data(#"{"barCorners":"nope"}"#.utf8))
        XCTAssertEqual(decoded.barCorners, .soft)
    }

    func testProviderAccentsRoundTripAndIgnoreBadValues() throws {
        var look = appearance(.barDouble, color: true)
        look.providerAccents = ["claude": .rgb(0xE8743B), "codex": .neutral]
        let data = try JSONEncoder().encode(look)
        XCTAssertEqual(try JSONDecoder().decode(MenuBarAppearance.self, from: data).providerAccents, look.providerAccents)
        let bad = try JSONDecoder().decode(MenuBarAppearance.self, from: Data(##"{"providerAccents":{"claude":"red","codex":"#3B82F6"}}"##.utf8))
        XCTAssertEqual(bad.providerAccents, ["codex": .rgb(0x3B82F6)])
        XCTAssertEqual(MenuBarAccent("#e8743b"), .rgb(0xE8743B))
    }

    func testAccentOnlyChangesThatProvidersColumn() {
        var look = appearance(.barDouble, color: true)
        let plain = MenuBarStripLayout.columns(for: content(pair, look))[0]
        look.providerAccents = ["claude": .rgb(0xE8743B)]
        let accented = MenuBarStripLayout.columns(for: content(pair, look))[0]
        XCTAssertFalse(plain.hasSameAppearance(as: accented))
        look.usesProviderAccents = false
        XCTAssertTrue(plain.hasSameAppearance(as: MenuBarStripLayout.columns(for: content(pair, look))[0]),
                      "turning the accents off draws the default again and keeps the picks")
        XCTAssertEqual(look.providerAccents["claude"], .rgb(0xE8743B))
        look.providerAccents = ["codex": .rgb(0xE8743B)]
        look.usesProviderAccents = true
        XCTAssertTrue(plain.hasSameAppearance(as: MenuBarStripLayout.columns(for: content(pair, look))[0]))
    }

    func testWriteAccentChoicesWhenAsked() throws {
        guard let dir = ProcessInfo.processInfo.environment["OPENUSAGE_STYLE_PREVIEW"] else { throw XCTSkip("preview only") }
        let view = MenuBarAccentChoices(kind: .claude, appearance: .constant({ var a = MenuBarAppearance(); a.providerAccents["claude"] = .rgb(0xE8743B); a.customAccents = [.rgb(0x112233), .rgb(0xAA44CC)]; return a }()))
            .frame(width: 300).padding(12).background(Color(white: 0.2)).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let cg = try XCTUnwrap(renderer.cgImage)
        let data = try XCTUnwrap(NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("accent-choices.png"))
    }

    func testCustomColorsReplaceWhileAdjustingAndMakeRoomWhenFull() {
        var look = MenuBarAppearance()
        look.rememberCustom(.rgb(1), replacing: nil)
        look.rememberCustom(.rgb(2), replacing: .rgb(1))
        XCTAssertEqual(look.customAccents, [.rgb(2)])
        for value in 10..<20 { look.rememberCustom(.rgb(UInt32(value)), replacing: nil) }
        XCTAssertEqual(look.customAccents.count, MenuBarAppearance.customAccentLimit)
        XCTAssertEqual(look.customAccents.last, .rgb(19))
        look.setAccent(.neutral, for: .claude)
        XCTAssertTrue(look.usesColor)
    }

    func testWriteCornerComparisonWhenAsked() throws {
        guard let dir = ProcessInfo.processInfo.environment["OPENUSAGE_STYLE_PREVIEW"] else { throw XCTSkip("preview only") }
        for style in [MenuBarStyle.barSingle, .barDouble, .barVertical, .gauge] {
            for corners in MenuBarBarCorners.allCases {
                let view = MenuBarGlyph(items: pair, style: style, ink: .white, usesColor: true, showsPace: true, corners: corners)
                    .padding(10).background(Color(white: 0.15))
                let renderer = ImageRenderer(content: view)
                renderer.scale = 10
                let cg = try XCTUnwrap(renderer.cgImage)
                let data = try XCTUnwrap(NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]))
                try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("c-\(style.rawValue)-\(corners.rawValue).png"))
            }
        }
    }

    func testWriteStyleGridWhenAsked() throws {
        guard let dir = ProcessInfo.processInfo.environment["OPENUSAGE_STYLE_PREVIEW"] else { throw XCTSkip("preview only") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for (name, color, scheme) in [("grid-mono-light", false, ColorScheme.light), ("grid-color-dark", true, .dark)] {
            let view = MenuBarStyleGrid(selection: .constant(.ringDouble), appearance: appearance(.text, color: color), allowsInherited: true)
                .frame(width: 330).padding(12)
                .background(scheme == .dark ? Color(white: 0.16) : Color(white: 0.96))
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let cg = try XCTUnwrap(renderer.cgImage)
            let data = try XCTUnwrap(NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    /// Writes every style, light and dark, for a look. `OPENUSAGE_STYLE_PREVIEW=<dir> swift test --filter MenuBarStyleTests`.
    func testWritePreviewsWhenAsked() throws {
        guard let dir = ProcessInfo.processInfo.environment["OPENUSAGE_STYLE_PREVIEW"] else { throw XCTSkip("preview only") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let items = pair + [item(chatGPT, "Session", fraction: 0.92, pace: 0.6, severity: .critical)]
        for style in MenuBarStyle.allCases {
            for color in [false, true] {
                let image = try XCTUnwrap(MenuBarStripRenderer.image(for: content(items, appearance(style, color: color))))
                for dark in [false, true] {
                    let size = NSSize(width: image.size.width + 24, height: 28)
                    let canvas = NSImage(size: size, flipped: false) { rect in
                        (dark ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
                        rect.fill()
                        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                        appearance.performAsCurrentDrawingAppearance {
                            if image.isTemplate {
                                let tinted = image.copy() as! NSImage
                                tinted.lockFocus()
                                (dark ? NSColor.white : NSColor.black).set()
                                NSRect(origin: .zero, size: tinted.size).fill(using: .sourceAtop)
                                tinted.unlockFocus()
                                tinted.draw(at: NSPoint(x: 12, y: (28 - image.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
                            } else {
                                image.draw(at: NSPoint(x: 12, y: (28 - image.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
                            }
                        }
                        return true
                    }
                    let rep = NSBitmapImageRep(data: canvas.tiffRepresentation!)!
                    let name = "\(style.rawValue)-\(color ? "color" : "mono")-\(dark ? "dark" : "light").png"
                    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
                }
            }
        }
    }
}
