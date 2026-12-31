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

/// Coordinates the store with side effects: notifications, widget reloads, and cloud sync.
@MainActor
public final class AppModel: ObservableObject {
    /// A reserved filter value representing uncategorized (“General”) cadences.
    /// Nil continues to mean “All categories.”
    public static let generalCategoryFilterID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    @Published public var document: StoreDocument
    @Published public var settings: UserSettings
    @Published public private(set) var showsExpiryFlash = false

    private let store: CountdownStore
    private let notifier: NotificationScheduler
    public let sync: CloudSync
    private var previouslyExpiredIDs: Set<UUID> = []
    private var hasEstablishedExpiryState = false
    private var isAppActive = false
    /// Held so the observer can be removed and the poll task cancelled on teardown.
    private var syncObserver: NSObjectProtocol?
    private var expiryPollTask: Task<Void, Never>?

    public init() {
        self.store = CountdownStore()
        self.document = store.document
        self.settings = UserSettings.load()
        self.notifier = NotificationScheduler()
        self.sync = CloudSync(store: store)
        // Adopt changes pushed by other devices while the app is running.
        self.syncObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.pullIfRemoteNewer()
            }
        }
        startExpiryPolling()
    }

    deinit {
        if let syncObserver {
            NotificationCenter.default.removeObserver(syncObserver)
        }
        expiryPollTask?.cancel()
    }

    /// Starts the foreground cadence-detection loop. The task is held so it can
    /// be cancelled when the app leaves the foreground.
    private func startExpiryPolling() {
        guard expiryPollTask == nil else { return }
        expiryPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.detectExpiryTransition()
            }
        }
    }

    private func stopExpiryPolling() {
        expiryPollTask?.cancel()
        expiryPollTask = nil
    }

    // MARK: - Read

    public var countdowns: [Countdown] {
        var list = document.countdowns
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

    public func setPinned(_ pinned: Bool, for id: UUID) {
        store.setPinned(pinned, for: id)
        reload()
    }

    public func setPaused(_ paused: Bool, for id: UUID) {
        store.update(id) { $0.paused = paused }
        reload()
    }

    /// Toggles automatic cycling while retaining the cycle currently in
    /// progress when it is disabled.
    public func setAutoReset(_ enabled: Bool, for id: UUID) {
        store.update(id) { countdown in
            guard countdown.isAutoResetEnabled != enabled else { return }
            if !enabled, countdown.schedule.mode == .recurring {
                countdown.schedule.anchor = CountdownMath.cycleStart(
                    for: countdown, now: .now, calendar: .current
                )
            }
            countdown.autoReset = enabled
        }
        reload()
    }

    public func move(id: UUID) {
        store.move(id: id)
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

    public func replaceDocument(_ document: StoreDocument) {
        store.replaceDocument(document)
        reload()
    }

    // MARK: - Reset

    /// Resets a countdown to the current moment (or a chosen date).
    public func reset(_ id: UUID, to date: Date) {
        guard document.countdowns.contains(where: { $0.id == id }) else { return }

        store.update(id) { countdown in
            // A reset is an explicit restart, so it also resumes a paused cadence.
            countdown.paused = false
            switch countdown.schedule.mode {
            case .recurring:
                countdown.schedule.anchor = date
            case .byDate:
                countdown.schedule.byDate = date
            }
        }
        reload()
    }

    /// Sets a cadence's next expiration to a requested remaining duration.
    public func reset(_ id: UUID, withRemaining amount: Int, unit: TimeUnit) {
        let now = Date.now
        let target = CountdownMath.advance(now, by: Period(amount: amount, unit: unit), calendar: .current)
        guard document.countdowns.contains(where: { $0.id == id }) else { return }
        store.update(id) { countdown in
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
        }
        reload()
    }

    // MARK: - Notifications

    public func refreshNotifications() {
        notifier.scheduleAll(in: document, announcements: [])
    }

    /// The app can only flash while it is visibly foregrounded. Local alerts
    /// still cover expiry while the app is backgrounded or closed.
    public func setAppActive(_ active: Bool) {
        isAppActive = active
        if active {
            // Adopt any remote changes while we were away, then resume the
            // foreground cadence check.
            pullIfRemoteNewer()
            startExpiryPolling()
            detectExpiryTransition()
        } else {
            stopExpiryPolling()
        }
    }

    private func detectExpiryTransition() {
        let now = Date.now
        let expired: Set<UUID> = Set(document.countdowns.compactMap { countdown -> UUID? in
            guard !countdown.isPaused,
                  countdown.notify.atExpiration,
                  CountdownMath.expirationDate(for: countdown, now: now, calendar: .current) <= now
            else { return nil }
            return countdown.id
        })
        defer {
            previouslyExpiredIDs = expired
            hasEstablishedExpiryState = true
        }
        guard hasEstablishedExpiryState, isAppActive,
              !expired.subtracting(previouslyExpiredIDs).isEmpty else { return }
        showsExpiryFlash = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            self?.showsExpiryFlash = false
        }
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
    public var appearance: AppearanceMode
    public var categoryFilter: UUID?

    public init(sortMode: Sorting,
                appearance: AppearanceMode,
                categoryFilter: UUID? = nil) {
        self.sortMode = sortMode
        self.appearance = appearance
        self.categoryFilter = categoryFilter
    }

    private static let defaults = UserDefaults.standard

    private static let keys = (
        sortMode: "settings.sortMode",
        appearance: "settings.appearance",
        categoryFilter: "settings.categoryFilter"
    )

    public static func load() -> UserSettings {
        let saved = defaults.string(forKey: keys.sortMode)
        let mode = saved.flatMap(Sorting.init(rawValue:)) ?? .name

        let appearanceRaw = defaults.string(forKey: keys.appearance)
        let appearance = appearanceRaw.flatMap(AppearanceMode.init(rawValue:)) ?? .system

        let filterRaw = defaults.string(forKey: keys.categoryFilter)
        let filter = filterRaw.flatMap(UUID.init(uuidString:))

        return UserSettings(sortMode: mode,
                             appearance: appearance,
                            categoryFilter: filter)
    }

    public func save() {
        UserDefaults.standard.set(sortMode.rawValue, forKey: UserSettings.keys.sortMode)
        UserDefaults.standard.set(appearance.rawValue, forKey: UserSettings.keys.appearance)
        UserDefaults.standard.set(categoryFilter?.uuidString, forKey: UserSettings.keys.categoryFilter)
    }
}
