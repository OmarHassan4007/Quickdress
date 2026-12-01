import XCTest
@testable import QuickdressCore

@MainActor
final class ContextBuilderTests: XCTestCase {
    private struct SourceFailed: Error {}

    private final class SlowContextSource: ContextSource {
        let id: String
        let priority: Int
        let facet: ContextFacet
        let answer: ContextContribution
        let delay: Duration

        init(id: String, facet: ContextFacet, priority: Int, answer: ContextContribution, delay: Duration) {
            self.id = id
            self.facet = facet
            self.priority = priority
            self.answer = answer
            self.delay = delay
        }

        func isAvailable() async -> Bool { true }

        func contribute(for date: Date) async throws -> ContextContribution {
            let delay = delay
            await Task.detached { try? await Task.sleep(for: delay) }.value
            return answer
        }
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var today: Date { now }

    private struct Setup {
        let builder: ContextBuilder
        let preferences: InMemoryPreferencesStore
        let log: EventLog
    }

    private func makeBuilder(_ sources: [any ContextSource], timeout: Duration = .milliseconds(200)) throws -> Setup {
        let registry = PluginRegistry()
        for source in sources {
            try registry.register(source)
        }
        let preferences = InMemoryPreferencesStore()
        let bus = EventBus()
        let log = EventLog(bus: bus)
        let fixedNow = now
        let builder = ContextBuilder(registry: registry, preferences: preferences, bus: bus, timeout: timeout, now: { fixedNow })
        return Setup(builder: builder, preferences: preferences, log: log)
    }

    private func forecast(_ temperature: Double, rain: Double = 0.1, hoursOld: Double = 0) -> Forecast {
        Forecast(
            date: today,
            averageApparentTemperature: temperature,
            precipitationChance: rain,
            fetchedAt: now.addingTimeInterval(-hoursOld * 3600)
        )
    }

    private func event(_ title: String, formal: Bool) -> CalendarEvent {
        CalendarEvent(id: title, title: title, start: today, end: today.addingTimeInterval(3600), isTaggedFormal: formal)
    }

    private func weather(_ id: String, priority: Int, _ result: Result<ContextContribution, Error>) -> FakeContextSource {
        FakeContextSource(id: id, facet: .weather, priority: priority, result: result)
    }

    private func calendar(_ id: String, priority: Int = 10, _ result: Result<ContextContribution, Error>) -> FakeContextSource {
        FakeContextSource(id: id, facet: .calendar, priority: priority, result: result)
    }

    func testUsesTheHighestPriorityWeatherSourceThatAnswersAndSavesIt() async throws {
        let answer = forecast(21)
        let setup = try makeBuilder([
            weather("low", priority: 10, .success(.forecast(forecast(5)))),
            weather("high", priority: 20, .success(.forecast(answer))),
        ])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.forecast, answer)
        XCTAssertFalse(context.isDegraded)
        XCTAssertEqual(setup.preferences.lastForecast, answer)
        XCTAssertTrue(setup.log.events.isEmpty)
    }

    func testFallsThroughAFailingSourceToTheNextOne() async throws {
        let answer = forecast(18)
        let setup = try makeBuilder([
            weather("broken", priority: 20, .failure(SourceFailed())),
            weather("backup", priority: 10, .success(.forecast(answer))),
        ])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.forecast, answer)
        XCTAssertFalse(context.isDegraded)
    }

    func testSkipsSourcesThatAreNotAvailable() async throws {
        let unavailable = weather("denied", priority: 20, .success(.forecast(forecast(35))))
        unavailable.available = false
        let answer = forecast(12)
        let setup = try makeBuilder([unavailable, weather("open", priority: 10, .success(.forecast(answer)))])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.forecast, answer)
    }

    func testIgnoresAnAnswerOfTheWrongKind() async throws {
        let answer = forecast(25)
        let setup = try makeBuilder([
            weather("confused", priority: 20, .success(.events([]))),
            weather("right", priority: 10, .success(.forecast(answer))),
        ])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.forecast, answer)
    }

    func testASlowSourceIsAbandonedAtTheTimeLimitEvenIfItIgnoresCancellation() async throws {
        let quick = forecast(20)
        let slow = SlowContextSource(id: "slow", facet: .weather, priority: 20, answer: .forecast(forecast(40)), delay: .seconds(3))
        let setup = try makeBuilder([slow, weather("quick", priority: 10, .success(.forecast(quick)))], timeout: .milliseconds(200))

        let start = Date()
        let context = await setup.builder.buildContext(for: today)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertEqual(context.forecast, quick)
        XCTAssertLessThan(elapsed, 1.5)
    }

    func testEveryWeatherSourceFailingUsesASavedForecastUnderTwelveHoursOld() async throws {
        let saved = forecast(15, hoursOld: 11)
        let setup = try makeBuilder([weather("broken", priority: 10, .failure(SourceFailed()))])
        setup.preferences.lastForecast = saved

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.forecast, saved)
        XCTAssertTrue(context.isDegraded)
        XCTAssertEqual(setup.log.events, [.contextDegraded(facet: .weather)])
    }

    func testASavedForecastTwelveHoursOldOrMoreIsNotUsed() async throws {
        let setup = try makeBuilder([weather("broken", priority: 10, .failure(SourceFailed()))])
        setup.preferences.lastForecast = forecast(15, hoursOld: 12)

        let context = await setup.builder.buildContext(for: today)

        XCTAssertNil(context.forecast)
        XCTAssertEqual(context.targetWarmth, 3)
        XCTAssertTrue(context.isDegraded)
    }

    func testLocationDeniedMeansMildWeatherAndADegradedBadge() async throws {
        let denied = weather("openmeteo", priority: 10, .success(.forecast(forecast(30))))
        denied.available = false
        let setup = try makeBuilder([denied])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertNil(context.forecast)
        XCTAssertEqual(context.targetWarmth, 3)
        XCTAssertFalse(context.needsOuterwear)
        XCTAssertTrue(context.isDegraded)
        XCTAssertEqual(setup.log.events, [.contextDegraded(facet: .weather)])
    }

    func testAFormalEventMakesTheDayFormalityFour() async throws {
        let setup = try makeBuilder([
            calendar("eventkit", .success(.events([event("Gym", formal: false), event("Group presentation", formal: true)]))),
        ])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.events.count, 2)
        XCTAssertEqual(context.formality, 4)
        XCTAssertFalse(context.isDegraded)
    }

    func testADayWithoutFormalEventsHasFormalityTwo() async throws {
        let setup = try makeBuilder([calendar("eventkit", .success(.events([event("Lunch", formal: false)])))])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.formality, 2)
    }

    func testTheFormalityOverrideAlwaysWins() async throws {
        let setup = try makeBuilder([calendar("eventkit", .success(.events([event("Wedding", formal: true)])))])
        setup.preferences.filters = DailyFilters(formalityOverride: 1)

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.formality, 1)
        XCTAssertEqual(context.filters, DailyFilters(formalityOverride: 1))
    }

    func testCalendarDeniedGivesNoEventsFormalityFromFiltersAndABadge() async throws {
        let denied = calendar("eventkit", .success(.events([event("Interview", formal: true)])))
        denied.available = false
        let setup = try makeBuilder([denied])
        setup.preferences.filters = DailyFilters(transport: .walking)

        let context = await setup.builder.buildContext(for: today)

        XCTAssertTrue(context.events.isEmpty)
        XCTAssertEqual(context.formality, 2)
        XCTAssertEqual(context.filters.transport, .walking)
        XCTAssertTrue(context.isDegraded)
        XCTAssertEqual(setup.log.events, [.contextDegraded(facet: .calendar)])
    }

    func testOnlyFailingSourcesStillGiveAUsableContext() async throws {
        let setup = try makeBuilder([
            weather("weather", priority: 10, .failure(SourceFailed())),
            calendar("calendar", .failure(SourceFailed())),
        ])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertNil(context.forecast)
        XCTAssertTrue(context.events.isEmpty)
        XCTAssertEqual(context.formality, 2)
        XCTAssertTrue(context.isDegraded)
        XCTAssertEqual(setup.log.events, [.contextDegraded(facet: .weather), .contextDegraded(facet: .calendar)])
    }

    func testNoSourcesRegisteredIsNotTreatedAsAFailure() async throws {
        let setup = try makeBuilder([])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertNil(context.forecast)
        XCTAssertTrue(context.events.isEmpty)
        XCTAssertFalse(context.isDegraded)
        XCTAssertTrue(setup.log.events.isEmpty)
    }

    func testWeatherAndCalendarTogether() async throws {
        let answer = forecast(21, rain: 0.1)
        let setup = try makeBuilder([
            weather("openmeteo", priority: 10, .success(.forecast(answer))),
            calendar("eventkit", .success(.events([event("Group presentation", formal: true)]))),
        ])

        let context = await setup.builder.buildContext(for: today)

        XCTAssertEqual(context.date, today)
        XCTAssertEqual(context.targetWarmth, 3)
        XCTAssertFalse(context.needsOuterwear)
        XCTAssertEqual(context.formality, 4)
        XCTAssertFalse(context.isDegraded)
    }

    func testFormalityRule() {
        let formal = [CalendarEvent(id: "1", title: "Viva", start: today, end: today, isTaggedFormal: true)]
        XCTAssertEqual(ContextBuilder.formality(of: formal, filters: DailyFilters()), 4)
        XCTAssertEqual(ContextBuilder.formality(of: [], filters: DailyFilters()), 2)
        XCTAssertEqual(ContextBuilder.formality(of: [], filters: DailyFilters(formalityOverride: 3)), 3)
        XCTAssertEqual(ContextBuilder.formality(of: formal, filters: DailyFilters(formalityOverride: 9)), 5)
        XCTAssertEqual(ContextBuilder.formality(of: formal, filters: DailyFilters(formalityOverride: 0)), 1)
    }
}
