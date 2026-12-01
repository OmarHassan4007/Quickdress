import XCTest
import QuickdressCore

@MainActor
final class OutfitEngineTests: XCTestCase {
    private struct SourceFailure: Error {}

    private final class TestClock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// 30 November 2026, 07:00 UTC.
    private lazy var morning = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 7))!

    private struct Subject {
        let engine: OutfitEngine
        let registry: PluginRegistry
        let items: InMemoryItemStore
        let preferences: InMemoryPreferencesStore
        let log: EventLog
        let clock: TestClock
    }

    /// An engine with in-memory stores and a first-fit recommender, so the tests check the
    /// engine's own rules and not the scoring.
    private func makeSubject(
        temperature: Double? = 20,
        recommenderTimeout: Duration = .milliseconds(100),
        withFirstFit: Bool = true
    ) throws -> Subject {
        let registry = PluginRegistry()
        let items = InMemoryItemStore()
        let preferences = InMemoryPreferencesStore()
        let bus = EventBus()
        let log = EventLog(bus: bus)
        let clock = TestClock(morning)

        if let temperature {
            let forecast = Forecast(
                date: morning,
                averageApparentTemperature: temperature,
                precipitationChance: 0.1,
                fetchedAt: morning
            )
            try registry.register(
                FakeContextSource(id: "weather", facet: .weather, priority: 10, result: .success(.forecast(forecast)))
            )
        }
        if withFirstFit {
            try registry.register(FirstFitRecommender())
        }
        let builder = ContextBuilder(
            registry: registry,
            preferences: preferences,
            bus: bus,
            timeout: .milliseconds(100),
            now: { clock.now }
        )
        let engine = OutfitEngine(
            registry: registry,
            items: items,
            preferences: preferences,
            contextBuilder: builder,
            bus: bus,
            calendar: calendar,
            now: { clock.now },
            recommenderTimeout: recommenderTimeout
        )
        return Subject(engine: engine, registry: registry, items: items, preferences: preferences, log: log, clock: clock)
    }

    @discardableResult
    private func stock(
        _ subject: Subject,
        _ categories: [QuickdressCore.Category] = [.top, .bottom, .shoes]
    ) throws -> [ClothingItem] {
        var added: [ClothingItem] = []
        for category in categories {
            let item = ClothingItem.sample(category)
            try subject.items.save(item)
            added.append(item)
        }
        return added
    }

    private func slots(of plan: OutfitPlan) -> Set<Slot> {
        Set(plan.outfit.pieces.keys)
    }

    // MARK: - Making an outfit

    func testAWardrobeWithoutEveryBaseSlotReportsWhatIsMissing() async throws {
        let subject = try makeSubject()
        try stock(subject, [.top])

        do {
            _ = try await subject.engine.todaysOutfit()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OutfitEngineError, .missing([.bottom, .shoes]))
        }
    }

    func testMakesAnOutfitWithATopABottomAndShoes() async throws {
        let subject = try makeSubject()
        try stock(subject)

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(slots(of: plan), [.top, .bottom, .shoes])
        XCTAssertEqual(plan.pieces.count, 3)
        XCTAssertFalse(plan.isWorn)
        XCTAssertEqual(subject.log.events, [.outfitGenerated(id: plan.outfit.id)])
    }

    func testOuterwearIsAddedWhenItIsColdAndTheWardrobeHasSome() async throws {
        let subject = try makeSubject(temperature: 8)
        try stock(subject, [.top, .bottom, .shoes, .outerwear])

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(slots(of: plan), [.top, .bottom, .shoes, .outerwear])
    }

    func testNoOuterwearWhenItIsWarm() async throws {
        let subject = try makeSubject(temperature: 26)
        try stock(subject, [.top, .bottom, .shoes, .outerwear])

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(slots(of: plan), [.top, .bottom, .shoes])
    }

    func testColdWeatherWithoutAnyOuterwearStillGivesAnOutfit() async throws {
        let subject = try makeSubject(temperature: 5)
        try stock(subject)

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(slots(of: plan), [.top, .bottom, .shoes])
    }

    // MARK: - Filters

    func testFiltersNarrowTheCandidates() async throws {
        let subject = try makeSubject()
        let navyTop = ClothingItem.sample(.top, .navy)
        let redTop = ClothingItem.sample(.top, .red)
        for item in [navyTop, redTop, .sample(.bottom), .sample(.shoes)] {
            try subject.items.save(item)
        }
        try subject.registry.register(FakeFilter(id: "reds-only") { $0.category != .top || $0.colour == .red })

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.outfit.pieces[.top], redTop.id)
        XCTAssertTrue(plan.relaxations.isEmpty)
    }

    func testAFilterThatWouldEmptyASlotIsSkippedForThatSlot() async throws {
        let subject = try makeSubject()
        try stock(subject)
        try subject.registry.register(FakeFilter(id: "keeps-nothing") { _ in false })

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(slots(of: plan), [.top, .bottom, .shoes])
        XCTAssertEqual(plan.relaxations, ["keeps-nothing"])
    }

    func testFiltersRunLowestPriorityNumberFirst() async throws {
        let subject = try makeSubject()
        let navyTop = ClothingItem.sample(.top, .navy)
        let redTop = ClothingItem.sample(.top, .red)
        let greenTop = ClothingItem.sample(.top, .green)
        for item in [navyTop, redTop, greenTop, .sample(.bottom), .sample(.shoes)] {
            try subject.items.save(item)
        }
        // Runs first: leaves red and green. Runs second: leaves green only.
        try subject.registry.register(FakeFilter(id: "second", priority: 20) { $0.category != .top || $0.colour == .green })
        try subject.registry.register(FakeFilter(id: "first", priority: 10) { $0.category != .top || $0.colour != .navy })

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.outfit.pieces[.top], greenTop.id)
    }

    // MARK: - Recommenders

    func testAHigherPriorityRecommenderIsUsedWithoutAnyChangeToTheEngine() async throws {
        let subject = try makeSubject()
        let wardrobe = try stock(subject)
        let chosen = Outfit(
            date: morning,
            pieces: [.top: wardrobe[0].id, .bottom: wardrobe[1].id, .shoes: wardrobe[2].id]
        )
        try subject.registry.register(FakeRecommender(id: "preferred", priority: 100, result: .success(chosen)))

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.outfit.id, chosen.id)
    }

    func testAnAnswerWithAnItemOutsideTheCandidatesIsRejected() async throws {
        let subject = try makeSubject()
        try stock(subject)
        let bogus = Outfit(date: morning, pieces: [.top: UUID(), .bottom: UUID(), .shoes: UUID()])
        let wrong = FakeRecommender(id: "wrong", priority: 100, result: .success(bogus))
        try subject.registry.register(wrong)

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertNotEqual(plan.outfit.id, bogus.id)
        XCTAssertEqual(wrong.calls, 1)
        XCTAssertEqual(plan.pieces.count, 3)
    }

    func testAnAnswerThatLeavesASlotOutIsRejected() async throws {
        let subject = try makeSubject()
        let wardrobe = try stock(subject)
        let partial = Outfit(date: morning, pieces: [.top: wardrobe[0].id, .bottom: wardrobe[1].id])
        try subject.registry.register(FakeRecommender(id: "partial", priority: 100, result: .success(partial)))

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(slots(of: plan), [.top, .bottom, .shoes])
    }

    func testARecommenderThatThrowsIsSkipped() async throws {
        let subject = try makeSubject()
        try stock(subject)
        try subject.registry.register(FakeRecommender(id: "broken", priority: 100, result: .failure(SourceFailure())))

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.pieces.count, 3)
    }

    func testASlowRecommenderIsSkippedAfterTheTimeLimit() async throws {
        let subject = try makeSubject(recommenderTimeout: .milliseconds(50))
        let wardrobe = try stock(subject)
        let chosen = Outfit(
            date: morning,
            pieces: [.top: wardrobe[0].id, .bottom: wardrobe[1].id, .shoes: wardrobe[2].id]
        )
        let slow = FakeRecommender(id: "slow", priority: 100, result: .success(chosen))
        slow.delay = .seconds(5)
        try subject.registry.register(slow)

        let started = ContinuousClock.now
        let plan = try await subject.engine.todaysOutfit()
        let elapsed = ContinuousClock.now - started

        XCTAssertNotEqual(plan.outfit.id, chosen.id)
        XCTAssertLessThan(elapsed, .seconds(2))
    }

    func testAnUnavailableRecommenderIsNotAsked() async throws {
        let subject = try makeSubject()
        let wardrobe = try stock(subject)
        let chosen = Outfit(
            date: morning,
            pieces: [.top: wardrobe[0].id, .bottom: wardrobe[1].id, .shoes: wardrobe[2].id]
        )
        let off = FakeRecommender(id: "off", priority: 100, result: .success(chosen))
        off.available = false
        try subject.registry.register(off)

        _ = try await subject.engine.todaysOutfit()

        XCTAssertEqual(off.calls, 0)
    }

    func testRecommendersAreToldAboutConsentAndConnection() async throws {
        let subject = try makeSubject()
        try stock(subject)
        subject.preferences.aiConsent = true
        let spy = FakeRecommender(id: "spy", priority: 100, result: .failure(SourceFailure()))
        try subject.registry.register(spy)

        _ = try await subject.engine.todaysOutfit()

        XCTAssertEqual(spy.lastEnvironment, RecommenderEnvironment(isOnline: true, aiConsent: true))
    }

    func testWithNoRecommenderTheEngineSaysSo() async throws {
        let subject = try makeSubject(withFirstFit: false)
        try stock(subject)

        do {
            _ = try await subject.engine.todaysOutfit()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OutfitEngineError, .noRecommendation)
        }
    }

    // MARK: - No repeats (FR-09)

    func testAnOutfitWornRecentlyIsNotRepeated() async throws {
        let subject = try makeSubject()
        let firstTop = ClothingItem.sample(.top, .navy)
        let secondTop = ClothingItem.sample(.top, .red)
        let bottom = ClothingItem.sample(.bottom)
        let shoes = ClothingItem.sample(.shoes)
        for item in [firstTop, secondTop, bottom, shoes] {
            try subject.items.save(item)
        }
        subject.items.wearLog = [
            WearRecord(
                date: morning.addingTimeInterval(-2 * 24 * 3600),
                combination: [firstTop.id, bottom.id, shoes.id]
            )
        ]

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.outfit.pieces[.top], secondTop.id)
        XCTAssertFalse(plan.relaxations.contains("no-repeat"))
    }

    func testAnOutfitWornLongAgoCanComeBack() async throws {
        let subject = try makeSubject()
        let wardrobe = try stock(subject)
        subject.items.wearLog = [
            WearRecord(
                date: morning.addingTimeInterval(-10 * 24 * 3600),
                combination: Set(wardrobe.map(\.id))
            )
        ]

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.outfit.combination, Set(wardrobe.map(\.id)))
        XCTAssertFalse(plan.relaxations.contains("no-repeat"))
    }

    func testZeroNoRepeatDaysAllowsAnyOutfit() async throws {
        let subject = try makeSubject()
        let wardrobe = try stock(subject)
        subject.preferences.noRepeatDays = 0
        subject.items.wearLog = [
            WearRecord(date: morning.addingTimeInterval(-3600), combination: Set(wardrobe.map(\.id)))
        ]

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertFalse(plan.relaxations.contains("no-repeat"))
    }

    func testWhenEverythingWasWornRecentlyTheRuleIsDroppedRatherThanFail() async throws {
        let subject = try makeSubject()
        let wardrobe = try stock(subject)
        subject.items.wearLog = [
            WearRecord(
                date: morning.addingTimeInterval(-24 * 3600),
                combination: Set(wardrobe.map(\.id))
            )
        ]

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.pieces.count, 3)
        XCTAssertTrue(plan.relaxations.contains("no-repeat"))
    }

    // MARK: - New outfit (FR-07)

    func testAnotherOutfitIsDifferentFromTheOnesAlreadyShown() async throws {
        let subject = try makeSubject()
        let tops = [ClothingItem.sample(.top, .navy), ClothingItem.sample(.top, .red), ClothingItem.sample(.top, .green)]
        for item in tops + [.sample(.bottom), .sample(.shoes)] {
            try subject.items.save(item)
        }

        let first = try await subject.engine.todaysOutfit()
        let second = try await subject.engine.anotherOutfit()
        let third = try await subject.engine.anotherOutfit()

        let seen = [first, second, third].map(\.outfit.combination)
        XCTAssertEqual(Set(seen).count, 3)
    }

    func testAnotherOutfitStartsAgainWhenEveryOneHasBeenShown() async throws {
        let subject = try makeSubject()
        try stock(subject)

        let first = try await subject.engine.todaysOutfit()
        let second = try await subject.engine.anotherOutfit()

        XCTAssertEqual(first.outfit.combination, second.outfit.combination)
    }

    // MARK: - Keeping today's outfit

    func testTodaysOutfitIsKeptWithinTheDay() async throws {
        let subject = try makeSubject()
        try stock(subject)

        let first = try await subject.engine.todaysOutfit()
        subject.clock.now = morning.addingTimeInterval(3 * 3600)
        let second = try await subject.engine.todaysOutfit()

        XCTAssertEqual(first.outfit.id, second.outfit.id)
        XCTAssertEqual(subject.log.events.filter { $0 == .outfitGenerated(id: first.outfit.id) }.count, 1)
    }

    func testTheNextDayGetsANewOutfit() async throws {
        let subject = try makeSubject()
        try stock(subject)

        let first = try await subject.engine.todaysOutfit()
        subject.clock.now = morning.addingTimeInterval(24 * 3600)
        let second = try await subject.engine.todaysOutfit()

        XCTAssertNotEqual(first.outfit.id, second.outfit.id)
    }

    func testDeletingAnItemInTheOutfitReplacesTheOutfit() async throws {
        let subject = try makeSubject()
        let extraTop = ClothingItem.sample(.top, .red)
        let wardrobe = try stock(subject)
        try subject.items.save(extraTop)

        let first = try await subject.engine.todaysOutfit()
        let usedTop = first.pieces[.top]!
        try subject.items.delete(usedTop)
        let second = try await subject.engine.todaysOutfit()

        XCTAssertNotEqual(second.outfit.id, first.outfit.id)
        XCTAssertNotEqual(second.pieces[.top]?.id, usedTop.id)
        XCTAssertEqual(second.pieces.count, 3)
        XCTAssertFalse(wardrobe.isEmpty)
    }

    func testChangingTheFiltersBuildsANewOutfitForThem() async throws {
        let subject = try makeSubject()
        try stock(subject)

        let first = try await subject.engine.todaysOutfit()
        subject.preferences.filters = DailyFilters(transport: .walking, comfortPriority: .high)
        let second = try await subject.engine.todaysOutfit()

        XCTAssertEqual(first.context.filters, DailyFilters())
        XCTAssertEqual(second.context.filters.transport, .walking)
        XCTAssertNotEqual(first.outfit.id, second.outfit.id)
    }

    // MARK: - Relaunch (FR-05)

    /// A new engine on the same stores, as after the app is closed and opened again.
    private func relaunch(_ subject: Subject) -> OutfitEngine {
        let bus = EventBus()
        let clock = subject.clock
        let builder = ContextBuilder(
            registry: subject.registry,
            preferences: subject.preferences,
            bus: bus,
            timeout: .milliseconds(100),
            now: { clock.now }
        )
        return OutfitEngine(
            registry: subject.registry,
            items: subject.items,
            preferences: subject.preferences,
            contextBuilder: builder,
            bus: bus,
            calendar: calendar,
            now: { clock.now },
            recommenderTimeout: .milliseconds(100)
        )
    }

    func testTodaysOutfitSurvivesARelaunch() async throws {
        let subject = try makeSubject()
        for item in [ClothingItem.sample(.top), .sample(.top, .red), .sample(.bottom), .sample(.shoes)] {
            try subject.items.save(item)
        }
        let first = try await subject.engine.todaysOutfit()

        let again = try await relaunch(subject).todaysOutfit()

        XCTAssertEqual(again.outfit, first.outfit)
        XCTAssertEqual(again.context.filters, first.context.filters)
    }

    func testAnotherOutfitAfterARelaunchStillSkipsWhatWasShown() async throws {
        let subject = try makeSubject()
        for item in [ClothingItem.sample(.top), .sample(.top, .red), .sample(.bottom), .sample(.shoes)] {
            try subject.items.save(item)
        }
        let first = try await subject.engine.todaysOutfit()
        let second = try await subject.engine.anotherOutfit()
        let relaunched = relaunch(subject)

        let restored = try await relaunched.todaysOutfit()
        let third = try await relaunched.anotherOutfit()

        XCTAssertEqual(restored.outfit, second.outfit)
        XCTAssertNotEqual(first.outfit.combination, second.outfit.combination)
        // Two tops and one of everything else gives two combinations, both shown, so the list starts again.
        XCTAssertEqual(third.outfit.pieces.count, 3)
    }

    func testAnOutfitFromAnotherDayIsNotRestored() async throws {
        let subject = try makeSubject()
        try stock(subject)
        let first = try await subject.engine.todaysOutfit()

        subject.clock.now = calendar.date(byAdding: .day, value: 1, to: morning)!
        let next = try await relaunch(subject).todaysOutfit()

        XCTAssertNotEqual(next.outfit.id, first.outfit.id)
    }

    func testAnOutfitChosenUnderOtherFiltersIsNotRestored() async throws {
        let subject = try makeSubject()
        try stock(subject)
        let first = try await subject.engine.todaysOutfit()

        subject.preferences.filters = DailyFilters(transport: .walking)
        let next = try await relaunch(subject).todaysOutfit()

        XCTAssertNotEqual(next.outfit.id, first.outfit.id)
        XCTAssertEqual(next.context.filters.transport, .walking)
    }

    func testAWornOutfitIsRestoredEvenIfTheFiltersChanged() async throws {
        let subject = try makeSubject()
        try stock(subject)
        _ = try await subject.engine.todaysOutfit()
        let worn = try await subject.engine.wearCurrentOutfit()

        subject.preferences.filters = DailyFilters(transport: .walking)
        let next = try await relaunch(subject).todaysOutfit()

        XCTAssertEqual(next.outfit, worn.outfit)
        XCTAssertTrue(next.isWorn)
    }

    func testARestoredOutfitWithADeletedPieceIsReplaced() async throws {
        let subject = try makeSubject()
        let items = try stock(subject)
        let replacement = ClothingItem.sample(.top, .red)
        try subject.items.save(replacement)
        let first = try await subject.engine.todaysOutfit()
        let usedTop = items.first { $0.category == .top }!
        if first.outfit.pieces[.top] == usedTop.id {
            try subject.items.delete(usedTop)
        } else {
            try subject.items.delete(replacement)
        }

        let next = try await relaunch(subject).todaysOutfit()

        XCTAssertNotEqual(next.outfit.id, first.outfit.id)
    }

    func testASwapIsKeptAcrossARelaunch() async throws {
        let subject = try makeSubject()
        let other = ClothingItem.sample(.shoes, .red)
        for item in [ClothingItem.sample(.top), .sample(.bottom), .sample(.shoes), other] {
            try subject.items.save(item)
        }
        _ = try await subject.engine.todaysOutfit()
        let swapped = try await subject.engine.replace(.shoes, with: other)

        let again = try await relaunch(subject).todaysOutfit()

        XCTAssertEqual(again.outfit, swapped.outfit)
    }

    func testEveryNewOutfitIsSaved() async throws {
        let subject = try makeSubject()
        try stock(subject)

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(subject.items.savedDay?.outfit, plan.outfit)
        XCTAssertEqual(subject.items.savedDay?.shown, [plan.outfit.combination])
    }

    // MARK: - Swaps (FR-06)

    func testAlternativesComeFromTheRegisteredProvider() async throws {
        let subject = try makeSubject()
        try stock(subject)
        let other = ClothingItem.sample(.top, .red)
        try subject.registry.register(FakeAlternatives(result: [other]))
        _ = try await subject.engine.todaysOutfit()

        let options = try await subject.engine.alternatives(for: .top)

        XCTAssertEqual(options, [other])
    }

    func testWithoutAProviderThereAreNoAlternatives() async throws {
        let subject = try makeSubject()
        try stock(subject)
        _ = try await subject.engine.todaysOutfit()

        let options = try await subject.engine.alternatives(for: .top)

        XCTAssertTrue(options.isEmpty)
    }

    func testAlternativesNeedAnOutfit() async throws {
        let subject = try makeSubject()

        do {
            _ = try await subject.engine.alternatives(for: .top)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OutfitEngineError, .noOutfit)
        }
    }

    func testReplacingAPieceChangesOnlyThatSlot() async throws {
        let subject = try makeSubject()
        try stock(subject)
        let replacement = ClothingItem.sample(.top, .red)
        try subject.items.save(replacement)
        let before = try await subject.engine.todaysOutfit()

        let after = try await subject.engine.replace(.top, with: replacement)

        XCTAssertEqual(after.outfit.pieces[.top], replacement.id)
        XCTAssertEqual(after.outfit.pieces[.bottom], before.outfit.pieces[.bottom])
        XCTAssertEqual(after.outfit.pieces[.shoes], before.outfit.pieces[.shoes])
        XCTAssertEqual(after.outfit.id, before.outfit.id)
    }

    func testReplacingWithAnItemFromAnotherSlotFails() async throws {
        let subject = try makeSubject()
        try stock(subject)
        _ = try await subject.engine.todaysOutfit()

        do {
            _ = try await subject.engine.replace(.top, with: .sample(.shoes))
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OutfitEngineError, .wrongSlot(.top))
        }
    }

    func testAnotherOutfitAfterASwapNeverGoesBackToTheSwappedOutfit() async throws {
        let subject = try makeSubject()
        let replacement = ClothingItem.sample(.top, .red)
        try stock(subject)
        try subject.items.save(replacement)
        _ = try await subject.engine.todaysOutfit()
        let swapped = try await subject.engine.replace(.top, with: replacement)

        let next = try await subject.engine.anotherOutfit()

        XCTAssertNotEqual(next.outfit.combination, swapped.outfit.combination)
    }

    // MARK: - Wearing (FR-09)

    func testWearingLogsTheOutfitOnceAndPublishesAnEvent() async throws {
        let subject = try makeSubject()
        try stock(subject)
        let plan = try await subject.engine.todaysOutfit()

        let worn = try await subject.engine.wearCurrentOutfit()
        let again = try await subject.engine.wearCurrentOutfit()

        XCTAssertTrue(worn.isWorn)
        XCTAssertTrue(again.isWorn)
        XCTAssertEqual(subject.items.wearLog.count, 1)
        XCTAssertEqual(subject.items.wearLog.first?.combination, plan.outfit.combination)
        XCTAssertEqual(subject.log.events.filter { $0 == .outfitWorn(id: plan.outfit.id) }.count, 1)
    }

    func testWearingNeedsAnOutfit() async throws {
        let subject = try makeSubject()

        do {
            _ = try await subject.engine.wearCurrentOutfit()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OutfitEngineError, .noOutfit)
        }
    }

    // MARK: - Offline (NFR-03)

    func testEveryContextSourceFailingStillGivesAnOutfit() async throws {
        let subject = try makeSubject(temperature: nil)
        try subject.registry.register(
            FakeContextSource(id: "weather", facet: .weather, result: .failure(SourceFailure()))
        )
        try subject.registry.register(
            FakeContextSource(id: "calendar", facet: .calendar, result: .failure(SourceFailure()))
        )
        try stock(subject)

        let plan = try await subject.engine.todaysOutfit()

        XCTAssertEqual(plan.pieces.count, 3)
        XCTAssertTrue(plan.context.isDegraded)
        XCTAssertNil(plan.context.forecast)
    }
}
