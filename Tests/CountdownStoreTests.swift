import XCTest
import Foundation

/// Tests for the persistence layer: the JSON store's mutations, sorting,
/// filtering, and round-trip through disk.
final class CountdownStoreTests: XCTestCase {

    private var tempDirectory: URL!
    private var store: CountdownStore!

    override func setUp() {
        super.setUp()
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CadenceStoreTests-\(UUID().uuidString)", isDirectory: true)
        store = CountdownStore(directory: tempDirectory)
    }

    override func tearDown() {
        store = nil
        if let tempDirectory {
            try? FileManager.default.removeItem(at: tempDirectory)
        }
        super.tearDown()
    }

    // MARK: - Helpers

    private func byDateSchedule(_ date: Date) -> Schedule {
        var schedule = Schedule(mode: .byDate)
        schedule.anchor = TestDate.utc(2024, 1, 1, 0, 0, 0)
        schedule.byDate = date
        return schedule
    }

    private func makeCountdown(id: UUID = UUID(),
                               name: String,
                               schedule: Schedule = Schedule(),
                               categoryID: UUID? = nil,
                               thresholds: [Threshold] = [],
                               notify: NotifyPrefs = NotifyPrefs(),
                               pinned: Bool = false,
                               order: Int = 0,
                               archived: Bool = false,
                               createdAt: Date = TestDate.utc(2024, 1, 1, 0, 0, 0),
                               updatedAt: Date = TestDate.utc(2024, 1, 1, 0, 0, 0)) -> Countdown {
        Countdown(id: id, name: name, schedule: schedule, categoryID: categoryID,
                thresholds: thresholds, notify: notify, pinned: pinned, order: order,
                archived: archived, createdAt: createdAt, updatedAt: updatedAt)
    }

    // MARK: - Init

    func testInitCreatesEmptyDocument() {
        XCTAssertTrue(store.document.countdowns.isEmpty)
        XCTAssertTrue(store.document.categories.isEmpty)
    }

    func testInitLoadsExistingDocument() {
        let c = makeCountdown(name: "Loaded")
        store.add(c)
        let reloaded = CountdownStore(directory: tempDirectory)
        XCTAssertEqual(reloaded.document.countdowns.count, 1)
        XCTAssertEqual(reloaded.document.countdowns.first?.name, "Loaded")
    }

    // MARK: - Add / Delete

    func testAddAppendsCountdown() {
        let c = makeCountdown(name: "First")
        store.add(c)
        XCTAssertEqual(store.document.countdowns.count, 1)
        XCTAssertEqual(store.document.countdowns.first?.name, "First")
    }

    func testAddPersistsToDisk() {
        let c = makeCountdown(name: "Persistent")
        store.add(c)
        let reloaded = CountdownStore(directory: tempDirectory)
        XCTAssertEqual(reloaded.document.countdowns.first?.name, "Persistent")
    }

    func testDeleteRemovesCountdown() {
        let c = makeCountdown(name: "ToDelete")
        store.add(c)
        store.delete(id: c.id)
        XCTAssertTrue(store.document.countdowns.isEmpty)
    }

    func testDeleteNonexistentIsNoop() {
        let c = makeCountdown(name: "Keep")
        store.add(c)
        store.delete(id: UUID())
        XCTAssertEqual(store.document.countdowns.count, 1)
    }

    // MARK: - Update / Upsert

    func testUpdateMutatesCountdown() {
        let c = makeCountdown(name: "Original")
        store.add(c)
        store.update(c.id) { $0.name = "Renamed" }
        XCTAssertEqual(store.document.countdowns.first?.name, "Renamed")
    }

    func testUpdateNonexistentIsNoop() {
        let c = makeCountdown(name: "Keep")
        store.add(c)
        store.update(UUID()) { $0.name = "Whatever" }
        XCTAssertEqual(store.document.countdowns.first?.name, "Keep")
    }

    func testUpsertExistingPreservesCreatedAt() {
        let originalCreated = TestDate.utc(2020, 1, 1, 0, 0, 0)
        let c = makeCountdown(name: "Original", createdAt: originalCreated)
        store.add(c)

        var modified = store.document.countdowns.first!
        modified.name = "Modified"
        store.upsert(modified)

        let updated = store.document.countdowns.first
        XCTAssertEqual(updated?.name, "Modified")
        XCTAssertEqual(updated?.createdAt, originalCreated)
    }

    func testUpsertNewAppends() {
        let c = makeCountdown(name: "New")
        store.upsert(c)
        XCTAssertEqual(store.document.countdowns.count, 1)
    }

    // MARK: - Archive / Pin

    func testSetArchived() {
        let c = makeCountdown(name: "Archivable")
        store.add(c)
        store.setArchived(true, for: c.id)
        XCTAssertTrue(store.document.countdowns.first?.archived ?? false)
        store.setArchived(false, for: c.id)
        XCTAssertFalse(store.document.countdowns.first?.archived ?? true)
    }

    func testSetPinned() {
        let c = makeCountdown(name: "Pinnable")
        store.add(c)
        store.setPinned(true, for: c.id)
        XCTAssertTrue(store.document.countdowns.first?.pinned ?? false)
    }

    // MARK: - Reorder / Move

    func testReorderSetsOrders() {
        let a = makeCountdown(name: "A")
        let b = makeCountdown(name: "B")
        let c = makeCountdown(name: "C")
        store.add(a)
        store.add(b)
        store.add(c)
        store.reorder(ids: [c.id, a.id, b.id])
        let names = store.document.countdowns.sorted { $0.order < $1.order }.map { $0.name }
        XCTAssertEqual(names, ["C", "A", "B"])
    }

    func testMoveSetsOrderBelowMin() {
        let a = makeCountdown(name: "A", order: 0)
        let b = makeCountdown(name: "B", order: 1)
        store.add(a)
        store.add(b)
        // Move B to the top: its order becomes min(0, 1) - 1 = -1.
        store.move(id: b.id)
        let sorted = store.document.countdowns.sorted { $0.order < $1.order }
        XCTAssertEqual(sorted.first?.name, "B")
        XCTAssertEqual(sorted.first?.order, -1)
    }
}
