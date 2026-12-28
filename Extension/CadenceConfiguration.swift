import AppIntents
import SwiftUI

// MARK: - Display mode

/// How the widget chooses which countdown(s) to show.
enum CadenceMode: String, AppEnum, CaseIterable, Codable, Hashable, Identifiable {
    case pinned
    case soonest
    case category
    case specific
    case nextToExpire

    var id: String { rawValue }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Display Mode")
    }

    static var caseDisplayRepresentations: [CadenceMode: DisplayRepresentation] {
        [
            .pinned: "Pinned",
            .soonest: "Soonest",
            .category: "Category",
            .specific: "Specific",
            .nextToExpire: "Next to Expire",
        ]
    }
}

// MARK: - Entities

/// A category the widget can be scoped to.
struct CategoryEntity: AppEntity, Identifiable, Hashable, Codable {
    var id: UUID
    var name: String

    static var all: [CategoryEntity] {
        let document = CountdownStoreReader.load()
        return document.categories
            .sorted { $0.name < $1.name }
            .map { CategoryEntity(id: $0.id, name: $0.name) }
    }

    static let defaultQuery = CategoryQuery()

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Category")
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

struct CategoryQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [CategoryEntity] {
        let all = CategoryEntity.all
        guard !identifiers.isEmpty else { return all }
        let wanted = Set(identifiers)
        return all.filter { wanted.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CategoryEntity] {
        CategoryEntity.all
    }

    func defaultResult() async throws -> CategoryEntity? {
        CategoryEntity.all.first
    }
}

/// A specific countdown the widget can be scoped to.
struct CountdownEntity: AppEntity, Identifiable, Hashable, Codable {
    var id: UUID
    var name: String

    static var all: [CountdownEntity] {
        let document = CountdownStoreReader.load()
        return document.countdowns
            .filter { !$0.archived && !$0.isPaused }
            .sorted { $0.name < $1.name }
            .map { CountdownEntity(id: $0.id, name: $0.name) }
    }

    static let defaultQuery = CountdownQuery()

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Countdown")
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

struct CountdownQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [CountdownEntity] {
        let all = CountdownEntity.all
        guard !identifiers.isEmpty else { return all }
        let wanted = Set(identifiers)
        return all.filter { wanted.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CountdownEntity] {
        CountdownEntity.all
    }

    func defaultResult() async throws -> CountdownEntity? {
        CountdownEntity.all.first
    }
}

// MARK: - Configuration

/// The intent the system presents while the user configures a widget.
struct CadenceConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Cadence Widget"
    static let description = IntentDescription(
        "Choose which countdowns your widget shows."
    )

    @Parameter(title: "Mode", default: .soonest)
    var mode: CadenceMode

    @Parameter(title: "Category")
    var category: CategoryEntity?

    @Parameter(title: "Countdown")
    var countdown: CountdownEntity?

    @Parameter(title: "Count", default: 6)
    var count: Int?

    init() {}

    init(mode: CadenceMode,
         category: CategoryEntity?,
         countdown: CountdownEntity?,
         count: Int) {
        self.mode = mode
        self.category = category
        self.countdown = countdown
        self.count = count
    }

    private enum CodingKeys: String, CodingKey {
        case mode, category, countdown, count
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = (try? container.decode(CadenceMode.self, forKey: .mode)) ?? .soonest
        category = try? container.decode(CategoryEntity.self, forKey: .category)
        countdown = try? container.decode(CountdownEntity.self, forKey: .countdown)
        count = (try? container.decode(Int.self, forKey: .count)) ?? CadenceConfigurationIntent.defaultCount
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(mode, forKey: .mode)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(countdown, forKey: .countdown)
        try container.encodeIfPresent(count, forKey: .count)
    }

    static let defaultCount = 6
}
