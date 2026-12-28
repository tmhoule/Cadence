import Foundation

/// A ready-made starting point for a new countdown.
public struct CountdownTemplate: Identifiable, Hashable {
    public let id: UUID
    public let name: String
    public let subtitle: String
    public let symbol: String
    public let period: Period
    public let accent: String?
    public let thresholds: [Threshold]

    public init(id: UUID = UUID(),
                name: String,
                subtitle: String,
                symbol: String,
                period: Period,
                accent: String? = nil,
                thresholds: [Threshold] = []) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.symbol = symbol
        self.period = period
        self.accent = accent
        self.thresholds = thresholds
    }
}

public enum TemplateLibrary {
    public static let all: [CountdownTemplate] = [
        CountdownTemplate(name: "6-Month Review", subtitle: "Recurring",
                          symbol: "arrow.triangle.2.circlepath",
                          period: Period(amount: 6, unit: .months)),
        CountdownTemplate(name: "2-Week Check-in", subtitle: "Recurring",
                          symbol: "arrow.triangle.2.circlepath",
                          period: Period(amount: 14, unit: .days)),
        CountdownTemplate(name: "Annual Physical", subtitle: "Recurring",
                          symbol: "heart.text.square",
                          period: Period(amount: 1, unit: .years),
                          accent: "#E56B6B",
                          thresholds: [
                            Threshold(amount: 14, unit: .days, tone: .yellow),
                            Threshold(amount: 7, unit: .days, tone: .orange),
                          ]),
        CountdownTemplate(name: "Home & Auto", subtitle: "Biennial",
                          symbol: "house.and.flag",
                          period: Period(amount: 2, unit: .years)),
        CountdownTemplate(name: "Aboadt Flight (Sep land)", subtitle: "90-Day window",
                          symbol: "tree.airplane",
                          period: Period(amount: 3, unit: .months),
                          accent: "#4A9FE8",
                          thresholds: [
                            Threshold(amount: 14, unit: .days, tone: .yellow),
                            Threshold(amount: 7, unit: .days, tone: .orange),
                          ]),
    ]
}