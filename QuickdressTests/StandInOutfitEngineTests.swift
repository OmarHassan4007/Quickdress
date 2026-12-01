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
    /// Context sources for the engine's ContextBuilder. Empty means no weather, as in the UI tests.
    private let registry = PluginRegistry()

    private func makeEngine(_ pieces: [ClothingItem]) throws -> (StandInOutfitEngine, TestWardrobe) {
        let wardrobe = TestWardrobe()
        for item in pieces {
            try wardrobe.manager.addItem(item, photo: TestWardrobe.jpeg)
        }
        let engine = StandInOutfitEngine(
            manager: wardrobe.manager,
            items: wardrobe.items,
            preferences: preferences,
            contextBuilder: ContextBuilder(registry: registry, preferences: preferences, bus: wardrobe.bus, timeout: .milliseconds(200)),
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

    // MARK: - Weather (FR-08)

    private func forecast(_ temperature: Double, rain: Double = 0) -> Forecast {
        Forecast(date: clock, averageApparentTemperature: temperature, precipitationChance: rain, fetchedAt: clock)
    }

    private let coat = ClothingItem(category: .outerwear, colour: .grey, warmth: 5, formality: 3, comfort: 3, seasons: [.winter])

    func testAColdDayAddsACoat() async throws {
        try registry.register(FakeWeather(.success(forecast(12))))
        let (engine, _) = try makeEngine(basics + [coat])

        let plan = try await engine.today()

        XCTAssertEqual(plan.context.forecast?.averageApparentTemperature, 12)
        XCTAssertEqual(plan.outfit.pieces[.outerwear], coat.id)
        XCTAssertEqual(Set(plan.pieces.keys), [.top, .bottom, .shoes, .outerwear])
    }

    func testAWarmDryDayNeedsNoCoat() async throws {
        try registry.register(FakeWeather(.success(forecast(26, rain: 0.1))))
        let (engine, _) = try makeEngine(basics + [coat])
        let plan = try await engine.today()
        XCTAssertNil(plan.outfit.pieces[.outerwear])
    }

    func testNoCoatInTheWardrobeStillGivesAnOutfit() async throws {
        try registry.register(FakeWeather(.success(forecast(8))))
        let (engine, _) = try makeEngine(basics)
        let plan = try await engine.today()
        XCTAssertEqual(Set(plan.pieces.keys), [.top, .bottom, .shoes])
    }

    func testAFailedSourceIsTriedAgainOnTheNextLoad() async throws {
        let weather = FakeWeather(.failure(URLError(.notConnectedToInternet)))
        try registry.register(weather)
        let (engine, _) = try makeEngine(basics + [coat])

        let offline = try await engine.today()
        XCTAssertTrue(offline.context.isDegraded)
        XCTAssertNil(offline.outfit.pieces[.outerwear])

        weather.result = .success(forecast(10))
        let online = try await engine.today()

        XCTAssertFalse(online.context.isDegraded)
        XCTAssertEqual(online.outfit.pieces[.outerwear], coat.id, "Fresh cold weather adds the coat")
        XCTAssertEqual(weather.calls, 2)
    }

    func testTheWeatherIsFetchedOnceADay() async throws {
        let weather = FakeWeather(.success(forecast(20)))
        try registry.register(weather)
        let (engine, _) = try makeEngine(basics)

        _ = try await engine.today()
        _ = try await engine.newOutfit()
        preferences.filters.transport = .walking
        let changed = try await engine.regenerate()
        _ = try await engine.today()

        XCTAssertEqual(weather.calls, 1)
        XCTAssertEqual(changed.context.filters.transport, .walking, "New filters show without fetching again")

        clock = clock.addingTimeInterval(24 * 3600)
        _ = try await engine.today()
        XCTAssertEqual(weather.calls, 2)
    }

    // MARK: - Calendar (FR-11, NFR-07)

    private func event(_ title: String, hour: Int, formal: Bool) -> CalendarEvent {
        let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: clock) ?? clock
        return CalendarEvent(id: title, title: title, start: start, end: start.addingTimeInterval(3600), isTaggedFormal: formal)
    }

    func testAFormalEventMakesTheDaySmart() async throws {
        let tee = piece(.top, .white, formality: 1)
        let shirt = piece(.top, .white, formality: 5)
        try registry.register(FakeCalendar(.success([event("Gym", hour: 7, formal: false), event("Group presentation", hour: 10, formal: true)])))
        let (engine, _) = try makeEngine([tee, shirt, piece(.bottom, .beige, formality: 3), piece(.shoes, .black, formality: 3)])

        let plan = try await engine.today()

        XCTAssertEqual(plan.context.formality, 4)
        XCTAssertEqual(plan.outfit.pieces[.top], shirt.id)
        XCTAssertEqual(plan.context.events.count, 2)
        XCTAssertTrue(plan.degraded.isEmpty)
    }

    func testTheOverrideBeatsTheCalendar() async throws {
        try registry.register(FakeCalendar(.success([event("Wedding", hour: 18, formal: true)])))
        preferences.filters.formalityOverride = 1
        let (engine, _) = try makeEngine(basics)
        let plan = try await engine.today()
        XCTAssertEqual(plan.context.formality, 1)
    }

    func testADeniedCalendarStillGivesAnOutfitWithItsNote() async throws {
        let denied = FakeCalendar(.success([event("Interview", hour: 9, formal: true)]))
        denied.available = false
        try registry.register(FakeWeather(.success(forecast(22))))
        try registry.register(denied)
        let (engine, _) = try makeEngine(basics)

        let plan = try await engine.today()

        XCTAssertEqual(plan.degraded, [.calendar])
        XCTAssertEqual(plan.context.formality, 2, "No events read, so the default formality")
        XCTAssertNotNil(plan.context.forecast, "The weather still comes through")
        XCTAssertEqual(plan.pieces.count, 3)
        XCTAssertEqual(denied.calls, 0, "A denied calendar is never read")
        XCTAssertEqual(DayTicket(context: plan.context, degraded: plan.degraded).notes, ["No calendar: formality from your filters"])
    }
}

/// A weather source that returns what a test sets, and counts the calls.
@MainActor
final class FakeWeather: ContextSource {
    let id = "test.weather"
    let facet = ContextFacet.weather
    var result: Result<Forecast, Error>
    private(set) var calls = 0

    init(_ result: Result<Forecast, Error>) {
        self.result = result
    }

    func isAvailable() async -> Bool { true }

    func contribute(for date: Date) async throws -> ContextContribution {
        calls += 1
        return .forecast(try result.get())
    }
}

/// A calendar source that returns what a test sets, and counts the reads.
@MainActor
final class FakeCalendar: ContextSource {
    let id = "test.calendar"
    let facet = ContextFacet.calendar
    var result: Result<[CalendarEvent], Error>
    var available = true
    private(set) var calls = 0

    init(_ result: Result<[CalendarEvent], Error>) {
        self.result = result
    }

    func isAvailable() async -> Bool { available }

    func contribute(for date: Date) async throws -> ContextContribution {
        calls += 1
        return .events(try result.get())
    }
}
