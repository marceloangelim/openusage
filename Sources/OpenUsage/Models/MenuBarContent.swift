import Foundation

struct MenuBarContent: Equatable {
    struct Item: Equatable, Identifiable {
        let id: String
        let provider: Provider
        let label: String
        let value: String
        /// How full the limit's bar or ring is. Nil for a reading without a cap, which stays text.
        var fraction: Double?
        /// Where an even pace through the window would be, measured the way the bar fills.
        var pace: Double?
        var severity: WidgetData.MeterSeverity = .normal
        /// A weekly window, which colored rings draw in blue so it reads apart from the session.
        var isWeekly = false
        /// Time until the window renews, like `2d` or `5h`, once the limit is used up.
        var resetLabel: String?

        var description: String { "\(provider.fullName) \(label) \(value)" }
    }

    var items: [Item] = []
    var updateAvailable = false
    var appearance = MenuBarAppearance()
    var availableWidth: CGFloat = .infinity

    var isEmpty: Bool { items.isEmpty }

    var accessibilityText: String {
        let update = updateAvailable ? [String(localized: "Update available")] : []
        return (items.map(\.description) + update).joined(separator: "; ")
    }
}

extension WidgetDataStore {
    /// The editor and status item use the same All Usage cards. Keep an explicitly chosen
    /// reading available to deselect even while the account has no value for it.
    func menuBarFamilies(using layout: LayoutStore) -> [DashboardFamily] {
        let selected = Set(layout.state.menuBarSelections.values.joined())
        return families(in: layout.displayGroups, keeping: selected)
    }

    func menuBarItems(using layout: LayoutStore, now: Date = Date()) -> [MenuBarContent.Item] {
        let accounts = menuBarFamilies(using: layout).flatMap(\.accounts)
        let selected = Set(accounts.flatMap { layout.menuBarIDs(for: $0) })
        return MenuBarContentBuilder.items(accounts: accounts, selected: selected, limit: layout.menuBarLimit, now: now) { line in
            !layout.menuBarPriorityOnly ||
                PriorityItem.Reason(line, now: now, burningFast: burningFast, useItOrLoseIt: showsUseItOrLoseIt) != nil
        }
    }
}

enum MenuBarContentBuilder {
    /// Days while a day or more is left, then hours, then minutes.
    static func shortCountdown(to date: Date, now: Date) -> String {
        let seconds = max(0, date.timeIntervalSince(now))
        if seconds >= 86_400 { return String(localized: "\(Int((seconds / 86_400).rounded(.down)))d") }
        if seconds >= 3_600 { return String(localized: "\(Int((seconds / 3_600).rounded(.down)))h") }
        return String(localized: "\(max(1, Int((seconds / 60).rounded(.down))))m")
    }

    /// Only accounts with a matching reading count. A unified card is already one account.
    static func items(
        accounts: [DashboardAccount], selected: Set<String>, limit: MenuBarLimit = .all, now: Date = Date(),
        include: (DashboardLine) -> Bool = { _ in true }
    ) -> [MenuBarContent.Item] {
        var items: [MenuBarContent.Item] = []
        var shown = 0
        for account in accounts {
            let readings = account.lines.compactMap { line -> MenuBarContent.Item? in
                guard line.isSelected(in: selected), include(line) else { return nil }
                let data = line.data
                var item = MenuBarContent.Item(id: line.id, provider: account.provider, label: data.title, value: data.menuBarValue)
                if data.hasMeterStyleToggle {
                    item.fraction = data.fraction
                    item.severity = data.severity
                    if data.isSpent, let resetsAt = data.resetsAt { item.resetLabel = MenuBarContentBuilder.shortCountdown(to: resetsAt, now: now) }
                    item.isWeekly = line.descriptor.key.lowercased().hasSuffix("weekly")
                    // The Pace Marks setting is for the dashboard; the menu bar has its own switch.
                    var paced = data
                    paced.showsPaceMarks = true
                    item.pace = paced.paceMark(now: now)
                } else if data.hasData, let value = data.values.first, let capacity = value.capacity, capacity > 0 {
                    // A balance drains from what it was filled to, whatever Show Usage As says.
                    let left = min(max(value.number / capacity, 0), 1)
                    let percentLeft = Int((left * 100).rounded())
                    item.fraction = left
                    item.severity = percentLeft <= data.priorityLimits.critical ? .critical
                        : percentLeft <= data.priorityLimits.warning ? .warning : .normal
                }
                return item
            }
            guard !readings.isEmpty else { continue }
            items.append(contentsOf: readings)
            shown += 1
            if shown == limit.count { break }
        }
        return items
    }
}
