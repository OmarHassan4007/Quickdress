import XCTest
import QuickdressCore
@testable import Quickdress

/// A `TodayEngine` that returns what a test sets, and counts the calls.
@MainActor
final class FakeTodayEngine: TodayEngine {
    var result: Result<DayPlan, Error>
    var options: [ClothingItem] = []
    private(set) var calls: [String] = []

    init(result: Result<DayPlan, Error>) {
        self.result = result
    }

    func today() async throws -> DayPlan {
        calls.append("today")
        return try result.get()
    }

    func newOutfit() async throws -> DayPlan {
        calls.append("newOutfit")
        return try result.get()
    }

    func regenerate() async throws -> DayPlan {
        calls.append("regenerate")
        return try result.get()
    }

    func alternatives(for slot: Slot) async throws -> [ClothingItem] {
        calls.append("alternatives(\(slot))")
        return options
    }

    func swap(_ slot: Slot, to item: ClothingItem) async throws -> DayPlan {
        calls.append("swap(\(slot))")
        var plan = try result.get()
        plan.outfit.pieces[slot] = item.id
        plan.pieces[slot] = item
        result = .success(plan)
        return plan
    }

    func markWorn() async throws -> DayPlan {
        calls.append("markWorn")
        var plan = try result.get()
        plan.isWorn = true
        result = .success(plan)
        return plan
    }
}

/// The Today screen's model against a fake engine (FR-05 to FR-07, FR-09, NFR-08).
@MainActor
final class TodayViewModelTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let shirt = ClothingItem(category: .top, colour: .white, warmth: 3, formality: 4, comfort: 4, seasons: [.autumn], number: 14)
    private let chinos = ClothingItem(category: .bottom, colour: .navy, warmth: 3, formality: 4, comfort: 4, seasons: [.autumn], number: 22)
    private let loafers = ClothingItem(category: .shoes, colour: .black, warmth: 3, formality: 4, comfort: 3, seasons: [.autumn], number: 31)
    private let coat = ClothingItem(category: .outerwear, colour: .grey, warmth: 5, formality: 3, comfort: 3, seasons: [.winter], number: 6)

    private func plan(_ pieces: [ClothingItem]) -> DayPlan {
        DayPlan(
            outfit: Outfit(date: date, pieces: Dictionary(uniqueKeysWithValues: pieces.map { ($0.category, $0.id) })),
            pieces: Dictionary(uniqueKeysWithValues: pieces.map { ($0.category, $0) }),
            context: DailyContext(date: date),
            isWorn: false
        )
    }

    private func makeModel(_ result: Result<DayPlan, Error>) -> (TodayViewModel, FakeTodayEngine, TestWardrobe) {
        let wardrobe = TestWardrobe()
        let engine = FakeTodayEngine(result: result)
        return (TodayViewModel(engine: engine, manager: wardrobe.manager, bus: wardrobe.bus), engine, wardrobe)
    }

    func testLoadShowsTheOutfitInLayoutOrder() async {
        let (model, _, _) = makeModel(.success(plan([loafers, shirt, coat, chinos])))
        await model.load()
        XCTAssertEqual(model.pieces.map(\.slot), [.outerwear, .top, .bottom, .shoes])
        XCTAssertEqual(model.pieces.map(\.item.id), [coat.id, shirt.id, chinos.id, loafers.id])
    }

    func testMissingSlotsShowTheAddItemPrompt() async {
        let (model, _, _) = makeModel(.failure(TodayEngineError.missing([.bottom, .shoes])))
        await model.load()
        XCTAssertEqual(model.state, .needsItems([.bottom, .shoes]))
        XCTAssertNil(model.plan)
    }

    func testOtherErrorsShowTheFailedState() async {
        let (model, _, _) = makeModel(.failure(TestError.saveFailed))
        await model.load()
        XCTAssertEqual(model.state, .failed)
    }

    func testSwapShowsTheOptionsThenReplacesThePiece() async {
        let (model, engine, _) = makeModel(.success(plan([shirt, chinos, loafers])))
        let tee = ClothingItem(category: .top, colour: .grey, warmth: 2, formality: 2, comfort: 5, seasons: [.autumn], number: 3)
        engine.options = [tee]
        await model.load()

        await model.showAlternatives(for: .top)
        XCTAssertEqual(model.swapChoice, TodayViewModel.SwapChoice(slot: .top, options: [tee]))

        await model.choose(tee, for: .top)
        XCTAssertNil(model.swapChoice)
        XCTAssertEqual(model.plan?.pieces[.top], tee)
        XCTAssertEqual(model.plan?.pieces[.bottom], chinos)
    }

    func testWearThisMarksTheOutfitWornAndStopsSwaps() async {
        let (model, engine, _) = makeModel(.success(plan([shirt, chinos, loafers])))
        await model.load()

        await model.wearThis()
        XCTAssertEqual(model.plan?.isWorn, true)

        await model.showAlternatives(for: .top)
        XCTAssertNil(model.swapChoice, "A worn outfit can't be changed")
        XCTAssertFalse(engine.calls.contains("alternatives(top)"))
    }

    func testNewOutfitThatIsTheSameShowsANotice() async {
        let (model, engine, _) = makeModel(.success(plan([shirt, chinos, loafers])))
        await model.load()
        await model.newOutfit()
        XCTAssertEqual(engine.calls, ["today", "newOutfit"])
        XCTAssertNotNil(model.notice)
    }

    func testAddingAnItemReloadsToday() async throws {
        let (model, engine, wardrobe) = makeModel(.failure(TodayEngineError.missing([.shoes])))
        await model.load()
        engine.result = .success(plan([shirt, chinos, loafers]))

        try wardrobe.manager.addItem(loafers, photo: TestWardrobe.jpeg)
        for _ in 0..<20 where model.plan == nil {
            await Task.yield()
        }

        XCTAssertNotNil(model.plan, "Saving the missing piece brings up an outfit")
    }

    func testChangedFiltersChooseAgain() async {
        let (model, engine, _) = makeModel(.success(plan([shirt, chinos, loafers])))
        await model.load()
        await model.filtersChanged()
        XCTAssertEqual(engine.calls, ["today", "regenerate"])
    }

    func testChangedFiltersKeepAWornOutfit() async {
        let (model, engine, _) = makeModel(.success(plan([shirt, chinos, loafers])))
        await model.load()
        await model.wearThis()
        await model.filtersChanged()
        XCTAssertEqual(engine.calls, ["today", "markWorn", "today"], "A worn outfit is only reloaded, not replaced")
    }

    func testFailedWeatherIsRetriedTwiceThenLeftAlone() async throws {
        var offline = plan([shirt, chinos, loafers])
        offline.degraded = [.weather]
        let wardrobe = TestWardrobe()
        let engine = FakeTodayEngine(result: .success(offline))
        let model = TodayViewModel(engine: engine, manager: wardrobe.manager, bus: wardrobe.bus, retryDelay: .milliseconds(20))

        await model.load()
        try await Task.sleep(for: .milliseconds(300))

        XCTAssertEqual(engine.calls, ["today", "today", "today"], "One load and two retries")
    }

    func testARetryStopsOnceTheWeatherArrives() async throws {
        var offline = plan([shirt, chinos, loafers])
        offline.degraded = [.weather]
        let wardrobe = TestWardrobe()
        let engine = FakeTodayEngine(result: .success(offline))
        let model = TodayViewModel(engine: engine, manager: wardrobe.manager, bus: wardrobe.bus, retryDelay: .milliseconds(20))

        await model.load()
        engine.result = .success(plan([shirt, chinos, loafers]))
        try await Task.sleep(for: .milliseconds(300))

        XCTAssertEqual(engine.calls, ["today", "today"])
        XCTAssertEqual(model.plan?.degraded, [])
    }

    func testADeniedCalendarIsNotRetried() async throws {
        var noCalendar = plan([shirt, chinos, loafers])
        noCalendar.degraded = [.calendar]
        let wardrobe = TestWardrobe()
        let engine = FakeTodayEngine(result: .success(noCalendar))
        let model = TodayViewModel(engine: engine, manager: wardrobe.manager, bus: wardrobe.bus, retryDelay: .milliseconds(20))

        await model.load()
        try await Task.sleep(for: .milliseconds(150))

        XCTAssertEqual(engine.calls, ["today"])
    }
}
