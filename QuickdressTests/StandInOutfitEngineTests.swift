import XCTest
import QuickdressCore
@testable import Quickdress

/// FR-05 to FR-07 and FR-09 through the stand-in engine the Today screen uses until week 2.
@MainActor
final class StandInOutfitEngineTests: XCTestCase {
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo") ?? .current
        return calendar
    }()

    private func piece(_ category: QuickdressCore.Category, _ colour: Palette, formality: Int = 2) -> ClothingItem {
        ClothingItem(category: category, colour: colour, warmth: 3, formality: formality, comfort: 4, seasons: [.autumn])
    }

    private let preferences = StandInPreferencesStore()

    private func makeEngine(_ pieces: [ClothingItem]) throws -> (StandInOutfitEngine, TestWardrobe) {
        let wardrobe = TestWardrobe()
        for item in pieces {
            try wardrobe.manager.addItem(item, photo: TestWardrobe.jpeg)
        }
        let engine = StandInOutfitEngine(
            manager: wardrobe.manager,
            items: wardrobe.items,
            preferences: preferences,
            bus: wardrobe.bus,
            calendar: calendar,
            now: { [unowned self] in self.clock }
        )
        return (engine, wardrobe)
    }

    private var basics: [ClothingItem] {
        [piece(.top, .white), piece(.top, .navy), piece(.bottom, .beige), piece(.bottom, .blue), piece(.shoes, .black)]
    }

    func testTodayGivesATopABottomAndShoes() async throws {
        let (engine, _) = try makeEngine(basics)
        let plan = try await engine.today()
        XCTAssertEqual(Set(plan.pieces.keys), [.top, .bottom, .shoes])
        XCTAssertEqual(plan.pieces.count, plan.outfit.pieces.count)
        XCTAssertFalse(plan.isWorn)
    }

    func testTodayKeepsTheSameOutfitAllDay() async throws {
        let (engine, _) = try makeEngine(basics)
        let first = try await engine.today()
        let again = try await engine.today()
        XCTAssertEqual(first.outfit, again.outfit)
    }

    func testMissingSlotsAreReported() async throws {
        let (engine, _) = try makeEngine([piece(.top, .white)])
        do {
            _ = try await engine.today()
            XCTFail("expected missing slots")
        } catch {
            XCTAssertEqual(error as? TodayEngineError, .missing([.bottom, .shoes]))
        }
    }

    func testNewOutfitIsDifferent() async throws {
        let (engine, _) = try makeEngine(basics)
        let first = try await engine.today()
        let second = try await engine.newOutfit()
        XCTAssertNotEqual(first.outfit.combination, second.outfit.combination)
    }

    func testNewOutfitStartsOverOnceEveryCombinationWasShown() async throws {
        let (engine, _) = try makeEngine([piece(.top, .white), piece(.bottom, .beige), piece(.shoes, .black)])
        let first = try await engine.today()
        let second = try await engine.newOutfit()
        XCTAssertEqual(first.outfit.combination, second.outfit.combination, "The only outfit there is comes back")
    }

    func testSwapReplacesOnePiece() async throws {
        let (engine, _) = try makeEngine(basics)
        let plan = try await engine.today()
        let options = try await engine.alternatives(for: .top)
        let other = try XCTUnwrap(options.first)
        XCTAssertNotEqual(other.id, plan.outfit.pieces[.top])

        let swapped = try await engine.swap(.top, to: other)

        XCTAssertEqual(swapped.outfit.pieces[.top], other.id)
        XCTAssertEqual(swapped.outfit.pieces[.bottom], plan.outfit.pieces[.bottom])
        XCTAssertEqual(swapped.pieces[.top], other)
    }

    func testMarkWornLogsTheOutfitOnceAndPublishesIt() async throws {
        let (engine, wardrobe) = try makeEngine(basics)
        var events: [AppEvent] = []
        wardrobe.bus.subscribe { events.append($0) }
        let plan = try await engine.today()

        let worn = try await engine.markWorn()
        _ = try await engine.markWorn()

        XCTAssertTrue(worn.isWorn)
        XCTAssertEqual(wardrobe.items.wearLog.map(\.combination), [plan.outfit.combination])
        XCTAssertEqual(events.filter { $0 == .outfitWorn(id: plan.outfit.id) }.count, 1)
    }

    func testAWornOutfitIsNotSuggestedAgainTheNextDay() async throws {
        let (engine, _) = try makeEngine(basics)
        let worn = try await engine.today()
        _ = try await engine.markWorn()

        clock = clock.addingTimeInterval(24 * 3600)
        let tomorrow = try await engine.today()

        XCTAssertNotEqual(tomorrow.outfit.combination, worn.outfit.combination)
        XCTAssertFalse(tomorrow.isWorn)
    }

    func testDeletingAPieceOfTodaysOutfitGivesANewOne() async throws {
        let (engine, wardrobe) = try makeEngine(basics)
        let plan = try await engine.today()
        let top = try XCTUnwrap(plan.pieces[.top])

        try wardrobe.manager.delete(top)
        let next = try await engine.today()

        XCTAssertNotEqual(next.outfit.pieces[.top], top.id)
    }

    func testFormalityOverrideChangesThePick() async throws {
        let tee = piece(.top, .white, formality: 1)
        let shirt = piece(.top, .white, formality: 5)
        let (engine, _) = try makeEngine([tee, shirt, piece(.bottom, .beige, formality: 3), piece(.shoes, .black, formality: 3)])

        let casual = try await engine.today()
        XCTAssertEqual(casual.outfit.pieces[.top], tee.id, "With no override the day is casual (2)")

        preferences.filters.formalityOverride = 5
        let formal = try await engine.regenerate()
        XCTAssertEqual(formal.outfit.pieces[.top], shirt.id)
        XCTAssertEqual(formal.context.formality, 5)
        XCTAssertEqual(formal.context.filters.formalityOverride, 5)
    }

    func testRegenerateCanReturnTheSameOutfit() async throws {
        let (engine, _) = try makeEngine(basics)
        let first = try await engine.today()
        let again = try await engine.regenerate()
        XCTAssertEqual(first.outfit.combination, again.outfit.combination, "Nothing changed, so the best outfit is still the best")
    }

    func testANoRepeatPeriodOfZeroAllowsYesterdaysOutfit() async throws {
        // One of each, so yesterday's outfit is the only one there is. With the default 7 days
        // it would be ruled out; with 0 it may be worn again.
        preferences.noRepeatDays = 0
        let (engine, _) = try makeEngine([piece(.top, .white), piece(.bottom, .beige), piece(.shoes, .black)])
        let worn = try await engine.today()
        _ = try await engine.markWorn()

        clock = clock.addingTimeInterval(24 * 3600)
        let tomorrow = try await engine.today()

        XCTAssertEqual(tomorrow.outfit.combination, worn.outfit.combination)
    }
}
