import Foundation
import Observation

/// Reads the persisted store from disk. Used by both the app (via the
/// observable facade below) and the widget extension.
public struct CountdownStoreReader {
    public static func load() -> StoreDocument {
        load(at: defaultDirectory) ?? StoreDocument()
    }

    public static func load(at directory: URL) -> StoreDocument? {
        let url = directory.appendingPathComponent("countdown-store.json", isDirectory: false)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONDecoder.cadence.decode(StoreDocument.self, from: data))
    }

    public static var defaultDirectory: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.cadence.countdown") {
            return url
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Cadence", isDirectory: true)
    }
}

public extension JSONEncoder {
    static var cadence: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom({ date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(ISO8601Format.string(from: date))
        })
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

public extension JSONDecoder {
    static var cadence: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom({ decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = ISO8601Format.date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
            }
            return date
        })
        return decoder
    }
}

public enum ISO8601Format {
    public static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    public static func date(from text: String) -> Date? {
        formatter.date(from: text)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        return formatter
    }()
}

/// The store: a JSON document in the App Group container so the app and
/// widgets read and write the same file.
@Observable
public final class CountdownStore {
    public static let shared = CountdownStore()

    private(set) public var document: StoreDocument
    private let url: URL

    public init(directory: URL? = nil) {
        let base = directory ?? CountdownStoreReader.defaultDirectory
        self.url = base.appendingPathComponent("countdown-store.json", isDirectory: false)

        if let loaded = CountdownStoreReader.load(at: base) {
            self.document = loaded
        } else {
            self.document = StoreDocument()
            try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            try? save()
        }
    }

    // MARK: - Read

    public func countdowns(sortedBy: Sorting, showingArchived: Bool = false) -> [Countdown] {
        let items = document.countdowns.filter { showingArchived || !$0.archived }
        switch sortedBy {
        case .manual:
            return items.sorted { first, second in
                if first.pinned != second.pinned { return first.pinned }
                return first.order < second.order
            }
        case .name:
            return items.sorted { first, second in
                if first.pinned != second.pinned { return first.pinned }
                return first.name < second.name
            }
        case .soonest:
            return items.sorted { first, second in
                if first.pinned != second.pinned { return first.pinned }
                let a = CountdownMath.expirationDate(for: first, now: .now, calendar: .current)
                let b = CountdownMath.expirationDate(for: second, now: .now, calendar: .current)
                return a < b
            }
        case .recent:
            return items.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    public func remaining(_ countdown: Countdown) -> TimeInterval {
        CountdownMath.expirationDate(for: countdown, now: .now, calendar: .current)
            .timeIntervalSinceNow
    }

    public func category(for id: UUID?) -> Category? {
        guard let id else { return nil }
        return document.categories.first { $0.id == id }
    }

    // MARK: - Mutations

    public func add(_ countdown: Countdown) {
        document.countdowns.append(countdown)
        touch()
    }

    public func update(_ id: UUID, mutate: (inout Countdown) -> Void) {
        guard let index = document.countdowns.firstIndex(where: { $0.id == id }) else { return }
        var countdown = document.countdowns[index]
        mutate(&countdown)
        countdown.updatedAt = Date()
        document.countdowns[index] = countdown
        touch()
    }

    public func upsert(_ countdown: Countdown) {
        if let index = document.countdowns.firstIndex(where: { $0.id == countdown.id }) {
            var copy = countdown
            copy.createdAt = document.countdowns[index].createdAt
            copy.updatedAt = Date()
            document.countdowns[index] = copy
        } else {
            document.countdowns.append(countdown)
        }
        touch()
    }

    public func delete(id: UUID) {
        document.countdowns.removeAll { $0.id == id }
        touch()
    }

    public func setArchived(_ archived: Bool, for id: UUID) {
        update(id) { $0.archived = archived }
    }

    public func setPinned(_ pinned: Bool, for id: UUID) {
        update(id) { $0.pinned = pinned }
    }

    public func reorder(ids: [UUID]) {
        for (offset, id) in ids.enumerated() {
            guard let index = document.countdowns.firstIndex(where: { $0.id == id }) else { continue }
            document.countdowns[index].order = offset
            document.countdowns[index].updatedAt = Date()
        }
        touch()
    }

    /// Moves a countdown to the top (or a given position) in the manual order.
    public func move(id: UUID, toTop: Bool = false) {
        let orders = document.countdowns.map(\.order)
        let target = (orders.min() ?? 0) - 1
        update(id) { $0.order = target }
        _ = toTop
    }

    /// Replaces the entire document (used by import / cloud sync).
    public func replaceDocument(_ newDocument: StoreDocument) {
        document = newDocument
        touch()
    }

    /// Restores a whole countdown from an undo snapshot.
    public func replace(_ countdown: Countdown) {
        if let index = document.countdowns.firstIndex(where: { $0.id == countdown.id }) {
            document.countdowns[index] = countdown
        } else {
            document.countdowns.append(countdown)
        }
        touch()
    }

    public func categories(sorted: Bool = true) -> [Category] {
        document.categories.sorted { $0.name < $1.name }
    }

    public func upsertCategory(_ category: Category) {
        if let index = document.categories.firstIndex(where: { $0.id == category.id }) {
            document.categories[index] = category
        } else {
            document.categories.append(category)
        }
        touch()
    }

    public func deleteCategory(_ id: UUID) {
        document.categories.removeAll { $0.id == id }
        for index in document.countdowns.indices where document.countdowns[index].categoryID == id {
            document.countdowns[index].categoryID = nil
        }
        touch()
    }

    // MARK: - Private

    private func touch() {
        document.updatedAt = Date()
        try? save()
    }

    private func save() throws {
        let data = try JSONEncoder.cadence.encode(document)
        try data.write(to: url, options: [.atomic])
    }
}

public enum Sorting: String, CaseIterable, Identifiable {
    case manual = "Manual"
    case soonest = "Soonest"
    case name = "Name"
    case recent = "Recently updated"

    public var id: String { rawValue }

    public var label: String { rawValue }
}
