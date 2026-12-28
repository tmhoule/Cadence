import Foundation
import SwiftUI
import WidgetKit

// MARK: - Color parsing

/// A plain color description so the widget can tint itself without depending on
/// the app's SwiftUI color assets.
struct WidgetColor: Codable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init?(rawValue: String) {
        // Accepts "#RRGGBB" or a tone name used by the app.
        switch rawValue.lowercased() {
        case "green", "#3ecf8e":
            self.init(red: 0.24, green: 0.81, blue: 0.56)
        case "yellow", "#e7c559":
            self.init(red: 0.91, green: 0.77, blue: 0.35)
        case "orange", "#e78559":
            self.init(red: 0.91, green: 0.52, blue: 0.35)
        case "red", "#e56b6b":
            self.init(red: 0.90, green: 0.42, blue: 0.42)
        default:
            if rawValue.hasPrefix("#"), rawValue.count == 7 {
                var hex = rawValue
                hex.removeFirst()
                guard let intValue = Int(hex, radix: 16) else { return nil }
                self.init(red: Double((intValue >> 16) & 0xFF),
                          green: Double((intValue >> 8) & 0xFF),
                          blue: Double(intValue & 0xFF))
            } else {
                return nil
            }
        }
    }

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

// MARK: - Snapshot model

/// The slice of a countdown the widget needs to render one frame.
struct WidgetCountdown: Identifiable, Hashable {
    let id: UUID
    let name: String
    let symbol: String
    let accent: WidgetColor?
    let categoryName: String?
    let valueText: String
    let unitText: String
    let fraction: Double
    let toneName: String
    let isExpired: Bool
    let isPinned: Bool
}

/// A timeline entry: the set of countdowns the widget shows at one moment.
struct CadenceEntry: TimelineEntry {
    let date: Date
    let countdowns: [WidgetCountdown]
}

// MARK: - Data

/// Loads the shared document and picks the countdowns a configuration asks for.
enum WidgetData {

    static func load() -> StoreDocument {
        CountdownStoreReader.load()
    }

    /// The visible, non-archived countdowns, filtered and ordered per config.
    static func selectedCountdowns(_ document: StoreDocument,
                                   config: CadenceConfigurationIntent) -> [Countdown] {
        let live = document.countdowns.filter { !$0.archived && !$0.isPaused }

        let selected: [Countdown]
        switch config.mode {
        case .pinned:
            selected = live.filter { $0.pinned }
        case .soonest:
            selected = live
        case .category:
            if let category = config.category {
                selected = live.filter { $0.categoryID == category.id }
            } else {
                selected = live
            }
        case .specific:
            if let countdown = config.countdown {
                selected = live.filter { $0.id == countdown.id }
            } else {
                selected = live
            }
        case .nextToExpire:
            selected = live
        }

        // Soonest-first by remaining seconds, then by name for stability.
        let sorted = selected.sorted { first, second in
            let a = remainingSeconds(first)
            let b = remainingSeconds(second)
            if a != b { return a < b }
            if first.pinned != second.pinned { return first.pinned }
            return first.name < second.name
        }

        let capped = max(1, min(config.count ?? CadenceConfigurationIntent.defaultCount, 20))
        return Array(sorted.prefix(capped))
    }

    static func remainingSeconds(_ countdown: Countdown) -> Int {
        let expiration = CountdownMath.expirationDate(for: countdown, now: .now, calendar: .current)
        let seconds = expiration.timeIntervalSinceNow
        return seconds > 0 ? Int(seconds) : 0
    }

    static func snapshot(for countdown: Countdown, categoryNames: [UUID: String]) -> WidgetCountdown {
        snapshot(for: countdown, at: .now, categoryNames: categoryNames)
    }

    /// The rendering model for one countdown at an arbitrary moment (used by the
    /// timeline provider so each entry carries the values for its own date).
    static func snapshot(for countdown: Countdown,
                         at date: Date,
                         categoryNames: [UUID: String]) -> WidgetCountdown {
        let snapshot = CountdownMath.snapshot(for: countdown, now: date, calendar: .current)
        return WidgetCountdown(
            id: countdown.id,
            name: countdown.name,
            symbol: countdown.symbol,
            accent: countdown.accent.flatMap { WidgetColor(rawValue: $0) },
            categoryName: countdown.categoryID.flatMap { categoryNames[$0] },
            valueText: snapshot.valueText,
            unitText: snapshot.unitText,
            fraction: snapshot.fraction,
            toneName: snapshot.toneName,
            isExpired: snapshot.remaining.isZero,
            isPinned: countdown.pinned
        )
    }

    static func tone(_ name: String) -> WidgetColor {
        WidgetColor(rawValue: name) ?? WidgetColor(red: 0.24, green: 0.81, blue: 0.56)
    }

    /// Category id -> name, for labels.
    static func categoryNames(_ document: StoreDocument) -> [UUID: String] {
        var map: [UUID: String] = [:]
        for category in document.categories { map[category.id] = category.name }
        return map
    }

    /// Builds the ordered set of countdowns a configuration asks for, capped.
    static func selected(_ document: StoreDocument, config: CadenceConfigurationIntent) -> [Countdown] {
        let live = document.countdowns.filter { !$0.archived && !$0.isPaused }
        let chosen: [Countdown]
        switch config.mode {
        case .pinned:
            chosen = live.filter { $0.pinned }
        case .soonest, .nextToExpire:
            chosen = live
        case .category:
            if let category = config.category {
                chosen = live.filter { $0.categoryID == category.id }
            } else {
                chosen = live
            }
        case .specific:
            if let countdown = config.countdown {
                chosen = live.filter { $0.id == countdown.id }
            } else {
                chosen = live
            }
        }
        let sorted = chosen.sorted { first, second in
            let a = remainingSeconds(first)
            let b = remainingSeconds(second)
            if a != b { return a < b }
            if first.pinned != second.pinned { return first.pinned }
            return first.name < second.name
        }
        let capped = max(1, min(config.count ?? CadenceConfigurationIntent.defaultCount, 12))
        return Array(sorted.prefix(capped))
    }
}
