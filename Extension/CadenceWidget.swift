import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Timeline provider

/// Builds the widget timeline from the shared store. Each timeline entry carries
/// the rendering values for its own date so the readout stays correct as the
/// timeline advances.
struct CadenceTimelineProvider: AppIntentTimelineProvider {
    typealias Intent = CadenceConfigurationIntent

    func placeholder(in context: Context) -> CadenceEntry {
        CadenceEntry(date: .now, countdowns: CadenceTimelineProvider.sample)
    }

    func snapshot(for configuration: CadenceConfigurationIntent,
                  in context: Context) async -> CadenceEntry {
        let document = WidgetData.load()
        return CadenceEntry(date: .now,
                            countdowns: WidgetData.selected(document, config: configuration)
                                .map { WidgetData.snapshot(for: $0, at: .now,
                                                            categoryNames: WidgetData.categoryNames(document)) })
    }

    func timeline(for configuration: CadenceConfigurationIntent,
                  in context: Context) async -> Timeline<CadenceEntry> {
        let document = WidgetData.load()
        let names = WidgetData.categoryNames(document)
        let chosen = WidgetData.selected(document, config: configuration)

        let dates = CadenceTimelineProvider.changePoints(for: chosen, from: .now)
        let entries = dates.map { date in
            CadenceEntry(date: date,
                         countdowns: chosen.map { WidgetData.snapshot(for: $0, at: date, categoryNames: names) })
        }
        let next = dates.drop { $0 <= .now }.first ?? Date().addingTimeInterval(3600)
        return Timeline(entries: entries, policy: .after(next))
    }

    /// The moments at which a displayed value changes, so the timeline only
    /// contains entries that actually change what the user sees.
    static func changePoints(for countdowns: [Countdown], from now: Date) -> [Date] {
        var dates: [Date] = [now]
        let calendar = Calendar.current
        if let hour = calendar.dateInterval(of: .hour, for: now)?.end { dates.append(hour) }
        if let day = calendar.dateInterval(of: .day, for: now)?.end { dates.append(day) }

        for countdown in countdowns {
            let expiration = CountdownMath.expirationDate(for: countdown, now: now, calendar: calendar)
            if expiration > now { dates.append(expiration) }
        }
        return Array(Set(dates)).sorted()
    }

    static var sample: [WidgetCountdown] {
        [
            WidgetCountdown(id: UUID(), name: "Night Currency", symbol: "clock.fill",
                            accent: nil, categoryName: "Aviation", valueText: "44",
                            unitText: "days left", fraction: 0.7, toneName: "Current",
                            isExpired: false, isPinned: true),
            WidgetCountdown(id: UUID(), name: "Oil Change", symbol: "car.fill",
                            accent: nil, categoryName: "Automotive", valueText: "5",
                            unitText: "days left", fraction: 0.3, toneName: "Imminent",
                            isExpired: false, isPinned: false),
        ]
    }
}

// MARK: - Color helpers

private func widgetAccent(_ entry: WidgetCountdown) -> Color {
    if let accent = entry.accent { return accent.color }
    return WidgetData.tone(entry.toneName).color
}

// MARK: - Countdown presentation

/// A single countdown readout: name, circular gauge, and the remaining value.
private struct WidgetCountdownView: View {
    let entry: WidgetCountdown
    var showsCategory: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsCategory {
                Text(entry.categoryName ?? entry.name)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .textCase(.uppercase)
                    .foregroundStyle(widgetAccent(entry).opacity(0.8))
                    .lineLimit(1)
            }
            Text(entry.name)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)

            HStack(spacing: 10) {
                CountdownGauge(fraction: entry.fraction, color: widgetAccent(entry),
                               diameter: 34, lineWidth: 4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.valueText)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(entry.unitText)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Family layouts

private struct SmallWidgetView: View {
    let entry: WidgetCountdown
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: entry.symbol)
                Text(entry.categoryName ?? "Timer")
            }
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .textCase(.uppercase)
            .foregroundStyle(.secondary)

            Spacer()

            ZStack {
                CountdownGauge(fraction: entry.fraction, color: widgetAccent(entry),
                               diameter: 52, lineWidth: 5)
                Text(entry.valueText)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)

            Text(entry.unitText)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumWidgetView: View {
    let entries: [WidgetCountdown]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if entries.isEmpty {
                empty
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                          spacing: 8) {
                    ForEach(entries) { entry in
                        WidgetCountdownView(entry: entry)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
            Text("Cadence")
        }
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
    }

    private var empty: some View {
        Text("No countdowns yet")
            .font(.system(size: 11, design: .rounded))
            .foregroundStyle(.secondary)
    }
}

private struct LargeWidgetView: View {
    let entries: [WidgetCountdown]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if entries.isEmpty {
                empty
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(entries) { entry in
                        WidgetCountdownView(entry: entry, showsCategory: false)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
            Text("Cadence")
        }
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
    }

    private var empty: some View {
        Text("No countdowns yet")
            .font(.system(size: 11, design: .rounded))
            .foregroundStyle(.secondary)
    }
}

// MARK: - Lock-screen (accessory) families

private struct RectangularWidgetView: View {
    let entry: WidgetCountdown
    var body: some View {
        HStack(spacing: 8) {
            CountdownGauge(fraction: entry.fraction, color: widgetAccent(entry),
                          diameter: 26, lineWidth: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Text(entry.unitText)
                    .font(.system(size: 9, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct CircularWidgetView: View {
    let entry: WidgetCountdown
    var body: some View {
        ZStack {
            CountdownGauge(fraction: entry.fraction, color: widgetAccent(entry),
                          diameter: 54, lineWidth: 5)
            VStack(spacing: 0) {
                Text(entry.valueText)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(entry.unitText)
                    .font(.system(size: 7, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Root view that picks the layout per family

private struct CadenceWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CadenceEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                if let first = entry.countdowns.first {
                    SmallWidgetView(entry: first)
                } else {
                    emptyText
                }
            case .systemMedium:
                MediumWidgetView(entries: Array(entry.countdowns.prefix(4)))
            case .systemLarge:
                LargeWidgetView(entries: Array(entry.countdowns.prefix(6)))
            case .accessoryRectangular:
                if let first = entry.countdowns.first {
                    RectangularWidgetView(entry: first)
                } else {
                    emptyText
                }
            case .accessoryCircular:
                if let first = entry.countdowns.first {
                    CircularWidgetView(entry: first)
                } else {
                    emptyText
                }
            default:
                emptyText
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var emptyText: some View {
        Text("Add a countdown in the app.")
            .font(.system(size: 11, design: .rounded))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Widget bundle

struct CadenceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "cadence.countdown",
                                intent: CadenceConfigurationIntent.self,
                                provider: CadenceTimelineProvider()) { entry in
            CadenceWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Theme.widgetBackground
                }
        }
        .configurationDisplayName("Cadence")
        .description("Your recurring deadlines, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryRectangular, .accessoryCircular])
    }
}

@main
struct CadenceWidgetBundle: WidgetBundle {
    var body: some Widget {
        CadenceWidget()
    }
}