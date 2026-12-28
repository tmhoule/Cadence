import Foundation
import SwiftUI
import Combine
import UserNotifications
import WidgetKit

/// Appearance / layout preferences that persist per-device (not per-countdown).
public enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// A one-slot undo log. Captures the countdown before a mutation so the user
/// can back out.
public struct UndoEntry: Identifiable {
    public let id = UUID()
    public let title: String
    public let countdownID: UUID
    public let before: Countdown
}

public final class UndoLog {
    public private(set) var entries: [UndoEntry] = []

    public func record(_ title: String, for id: UUID, before: Countdown) {
        entries.insert(UndoEntry(title: title, countdownID: id, before: before), at: 0)
        if entries.count > 10 { entries.removeLast(entries.count - 10) }
    }

    public func entry(for id: UUID) -> UndoEntry? {
        entries.first { $0.countdownID == id }
    }

    @discardableResult
    public func remove(id: UUID) -> UndoEntry? {
        guard let index = entries.firstIndex(where: { $0.countdownID == id }) else { return nil }
        return entries.remove(at: index)
    }
}

/// Coordinates the store with side effects: notifications, widget reloads,
/// cloud sync, and undo.
@MainActor
public final class AppModel: ObservableObject {
    /// A reserved filter value representing uncategorized (“General”) cadences.
    /// Nil continues to mean “All categories.”
    public static let generalCategoryFilterID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    @Published public var document: StoreDocument
    @Published public var settings: UserSettings
    @Published public var lastUndo: UndoEntry?

    private let store: CountdownStore
    private let notifier: NotificationScheduler
    public let sync: CloudSync
    private let undo = UndoLog()

    public init() {
        self.store = CountdownStore()
        self.document = store.document
        self.settings = UserSettings.load()
        self.notifier = NotificationScheduler()
        self.sync = CloudSync(store: store)
    }

    // MARK: - Read

    public var countdowns: [Countdown] {
        var list = document.countdowns
        if !settings.showArchived {
            list = list.filter { !$0.archived }
        }
        if let filter = settings.categoryFilter {
            if filter == Self.generalCategoryFilterID {
                list = list.filter { $0.categoryID == nil }
            } else {
                list = list.filter { $0.categoryID == filter }
            }
        }
        switch settings.sortMode {
        case .manual:
            return list.sorted { first, second in
                if first.isPaused != second.isPaused { return !first.isPaused }
                if first.pinned != second.pinned { return first.pinned }
                return first.order < second.order
            }
        case .name:
            return list.sorted { first, second in
                if first.isPaused != second.isPaused { return !first.isPaused }
                if first.pinned != second.pinned { return first.pinned }
                return first.name < second.name
            }
        case .soonest:
            return list.sorted { first, second in
                if first.isPaused != second.isPaused { return !first.isPaused }
                if first.pinned != second.pinned { return first.pinned }
                return expiration(for: first) < expiration(for: second)
            }
        case .recent:
            return list.sorted { first, second in
                if first.isPaused != second.isPaused { return !first.isPaused }
                if first.pinned != second.pinned { return first.pinned }
                return first.updatedAt > second.updatedAt
            }
        }
    }

    public var categories: [Category] {
        document.categories.sorted { $0.name < $1.name }
    }

    public func category(for id: UUID?) -> Category? {
        guard let id else { return nil }
        return document.categories.first { $0.id == id }
    }

    public func expiration(for countdown: Countdown) -> Date {
        CountdownMath.expirationDate(for: countdown, now: .now, calendar: .current)
    }

    public func snapshot(for countdown: Countdown) -> CycleSnapshot {
        CountdownMath.snapshot(for: countdown, now: .now, calendar: .current)
    }

    // MARK: - Mutations

    public func add(_ countdown: Countdown) {
        store.add(countdown)
        reload()
    }

    public func update(_ id: UUID, mutate: (inout Countdown) -> Void) {
        store.update(id, mutate: mutate)
        reload()
    }

    public func upsert(_ countdown: Countdown) {
        store.upsert(countdown)
        reload()
    }

    public func delete(id: UUID) {
        store.delete(id: id)
        reload()
    }

    public func setArchived(_ archived: Bool, for id: UUID) {
        store.setArchived(archived, for: id)
        reload()
    }

    public func setPinned(_ pinned: Bool, for id: UUID) {
        store.setPinned(pinned, for: id)
        reload()
    }

    public func setPaused(_ paused: Bool, for id: UUID) {
        store.update(id) { $0.paused = paused }
        reload()
    }

    public func move(id: UUID, toTop: Bool) {
        store.move(id: id, toTop: toTop)
        reload()
    }

    /// Persists the order established by dragging tiles in the manual dashboard.
    public func reorder(ids: [UUID]) {
        store.reorder(ids: ids)
        reload()
    }

    /// Moves one cadence before another in the persistent manual order.
    public func moveInManualOrder(_ draggedID: UUID, before targetID: UUID) {
        guard draggedID != targetID else { return }
        var ordered = document.countdowns.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            return $0.order < $1.order
        }
        guard let source = ordered.firstIndex(where: { $0.id == draggedID }),
              let target = ordered.firstIndex(where: { $0.id == targetID }) else { return }
        let item = ordered.remove(at: source)
        let insertion = ordered.firstIndex(where: { $0.id == targetID }) ?? target
        ordered.insert(item, at: insertion)
        reorder(ids: ordered.map(\.id))
    }

    public func upsertCategory(_ category: Category) {
        store.upsertCategory(category)
        reload()
    }

    public func deleteCategory(_ id: UUID) {
        store.deleteCategory(id)
        reload()
    }

    // MARK: - Settings

    public func setSorting(_ mode: Sorting) {
        settings.sortMode = mode
        reload()
    }

    public func setCategoryFilter(_ id: UUID?) {
        settings.categoryFilter = id
        reload()
    }

    public func setShowArchived(_ flag: Bool) {
        settings.showArchived = flag
        reload()
    }

    public func setAppearance(_ mode: AppearanceMode) {
        settings.appearance = mode
        reload()
    }

    public func setSync(_ enabled: Bool) {
        sync.isEnabled = enabled
        if enabled {
            sync.push()
        }
        reload()
    }

    public func pullIfRemoteNewer() {
        if sync.pullIfRemoteNewer() {
            reload()
        }
    }

    public func replaceDocument(_ document: StoreDocument, archiveBeforeSync: Bool = false) {
        store.replaceDocument(document)
        reload()
    }

    // MARK: - Reset

    /// Resets a countdown to the current moment (or a chosen date) and records
    /// the previous completion in its history.
    public func reset(_ id: UUID, to date: Date) {
        guard let before = document.countdowns.first(where: { $0.id == id }) else { return }
        undo.record("Reset “\(before.name)”", for: id, before: before)

        store.update(id) { countdown in
            let previous = CountdownMath.expirationDate(for: countdown, now: .now, calendar: .current)
            // A reset is an explicit restart, so it also resumes a paused cadence.
            countdown.paused = false
            switch countdown.schedule.mode {
            case .recurring:
                countdown.schedule.anchor = date
            case .byDate:
                countdown.schedule.byDate = date
            }
            countdown.history.insert(
                ResetEntry(performedAt: .now, resetTo: date, previousExpiration: previous),
                at: 0
            )
        }
        lastUndo = undo.entry(for: id)
        reload()
    }

    /// Sets a cadence's next expiration to a requested remaining duration.
    public func reset(_ id: UUID, withRemaining amount: Int, unit: TimeUnit) {
        let now = Date.now
        let target = CountdownMath.advance(now, by: Period(amount: amount, unit: unit), calendar: .current)
        guard let before = document.countdowns.first(where: { $0.id == id }) else { return }
        undo.record("Reset “\(before.name)”", for: id, before: before)
        store.update(id) { countdown in
            let previous = CountdownMath.expirationDate(for: countdown, now: now, calendar: .current)
            countdown.paused = false
            switch countdown.schedule.mode {
            case .recurring:
                // Keep the configured cycle length but move its start so the
                // next occurrence is exactly the requested remaining time.
                countdown.schedule.anchor = Calendar.current.date(
                    byAdding: CountdownMath.component(for: countdown.schedule.period.unit),
                    value: -countdown.schedule.period.amount,
                    to: target
                ) ?? now
            case .byDate:
                countdown.schedule.byDate = target
                countdown.schedule.anchor = now
            }
            countdown.history.insert(ResetEntry(performedAt: now, resetTo: target, previousExpiration: previous), at: 0)
        }
        reload()
    }

    /// Restores the countdown to the state captured before its last reset.
    public func undoReset(_ id: UUID) {
        guard let entry = undo.remove(id: id) else {
            lastUndo = nil
            return
        }
        store.replace(entry.before)
        lastUndo = nil
        reload()
    }

    // MARK: - Notifications

    public func refreshNotifications() {
        notifier.scheduleAll(in: document, announcements: [])
    }

    // MARK: - Widgets & sync

    private func reload() {
        document = store.document
        settings.save()
        WidgetCenter.shared.reloadAllTimelines()
        notifier.scheduleAll(in: document, announcements: [])
        sync.push()
    }
}

// MARK: - Settings

public struct UserSettings {
    public var sortMode: Sorting
    public var showArchived: Bool
    public var appearance: AppearanceMode
    public var categoryFilter: UUID?

    public init(sortMode: Sorting,
                showArchived: Bool,
                appearance: AppearanceMode,
                categoryFilter: UUID? = nil) {
        self.sortMode = sortMode
        self.showArchived = showArchived
        self.appearance = appearance
        self.categoryFilter = categoryFilter
    }

    private static let defaults = UserDefaults.standard

    private static let keys = (
        sortMode: "settings.sortMode",
        showArchived: "settings.showArchived",
        appearance: "settings.appearance",
        categoryFilter: "settings.categoryFilter"
    )

    public static func load() -> UserSettings {
        let saved = defaults.string(forKey: keys.sortMode)
        let mode = saved.flatMap(Sorting.init(rawValue:)) ?? .name

        let archived = defaults.bool(forKey: keys.showArchived)
        let appearanceRaw = defaults.string(forKey: keys.appearance)
        let appearance = appearanceRaw.flatMap(AppearanceMode.init(rawValue:)) ?? .system

        let filterRaw = defaults.string(forKey: keys.categoryFilter)
        let filter = filterRaw.flatMap(UUID.init(uuidString:))

        return UserSettings(sortMode: mode,
                            showArchived: archived,
                            appearance: appearance,
                            categoryFilter: filter)
    }

    public func save() {
        UserDefaults.standard.set(sortMode.rawValue, forKey: UserSettings.keys.sortMode)
        UserDefaults.standard.set(showArchived, forKey: UserSettings.keys.showArchived)
        UserDefaults.standard.set(appearance.rawValue, forKey: UserSettings.keys.appearance)
        UserDefaults.standard.set(categoryFilter?.uuidString, forKey: UserSettings.keys.categoryFilter)
    }
}
