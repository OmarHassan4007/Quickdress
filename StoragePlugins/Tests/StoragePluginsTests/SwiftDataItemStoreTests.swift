import XCTest
import SwiftData
import QuickdressCore
import StoragePlugins

@MainActor
final class SwiftDataItemStoreTests: XCTestCase {
    private func makeStore() throws -> SwiftDataItemStore {
        try SwiftDataItemStore(container: SwiftDataItemStore.makeContainer(inMemory: true))
    }

    private func makeItem(_ category: QuickdressCore.Category, _ colour: Palette) -> ClothingItem {
        ClothingItem(category: category, colour: colour, warmth: 3, formality: 2, comfort: 4, seasons: [.autumn])
    }

    private func savedDay(_ day: Date, filters: DailyFilters = DailyFilters()) -> SavedDay {
        let outfit = Outfit(
            date: day,
            pieces: [.top: UUID(), .bottom: UUID(), .shoes: UUID()]
        )
        return SavedDay(day: day, outfit: outfit, shown: [outfit.combination], filters: filters)
    }

    func testNoSavedDayAtFirst() throws {
        XCTAssertNil(try makeStore().fetchSavedDay(for: Date(timeIntervalSince1970: 0)))
    }

    func testASavedDayComesBackUnchanged() throws {
        let store = try makeStore()
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let saved = savedDay(day, filters: DailyFilters(transport: .walking, comfortPriority: .high, formalityOverride: 3))

        try store.saveDay(saved)

        XCTAssertEqual(try store.fetchSavedDay(for: day), saved)
    }

    func testSavingAgainReplacesTheDayAndOnlyTheLatestIsKept() throws {
        let store = try makeStore()
        let first = Date(timeIntervalSince1970: 1_800_000_000)
        let second = first.addingTimeInterval(86_400)
        let replacement = savedDay(first)

        try store.saveDay(savedDay(first))
        try store.saveDay(replacement)
        XCTAssertEqual(try store.fetchSavedDay(for: first), replacement)

        try store.saveDay(savedDay(second))
        XCTAssertNil(try store.fetchSavedDay(for: first))
        XCTAssertNotNil(try store.fetchSavedDay(for: second))
    }

    func testEmptyStoreHasNoItems() throws {
        XCTAssertEqual(try makeStore().fetchItems(), [])
    }

    func testSavedItemsCanBeFetched() throws {
        let store = try makeStore()
        let top = makeItem(.top, .white)
        let shoes = makeItem(.shoes, .black)

        try store.save(top)
        try store.save(shoes)

        XCTAssertEqual(Set(try store.fetchItems()), [top, shoes])
    }

    func testSavingAnExistingItemUpdatesIt() throws {
        let store = try makeStore()
        var item = makeItem(.top, .white)
        try store.save(item)

        item.colour = .green
        item.comfort = 5
        try store.save(item)

        XCTAssertEqual(try store.fetchItems(), [item])
    }

    func testDeleteRemovesTheItem() throws {
        let store = try makeStore()
        let top = makeItem(.top, .white)
        let shoes = makeItem(.shoes, .black)
        try store.save(top)
        try store.save(shoes)

        try store.delete(top)

        XCTAssertEqual(try store.fetchItems(), [shoes])
    }

    func testDeletingAnUnknownItemDoesNothing() throws {
        let store = try makeStore()
        let top = makeItem(.top, .white)
        try store.save(top)

        try store.delete(makeItem(.shoes, .black))

        XCTAssertEqual(try store.fetchItems(), [top])
    }
}
