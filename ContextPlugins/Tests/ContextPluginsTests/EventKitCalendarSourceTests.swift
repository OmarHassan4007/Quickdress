import QuickdressCore
import XCTest
@testable import ContextPlugins

@MainActor
final class EventKitCalendarSourceTests: XCTestCase {
    private let day = TestCalendar.date(29, 7)

    private func makeSource(_ reader: FakeCalendar) -> EventKitCalendarSource {
        EventKitCalendarSource(reader: reader, calendar: TestCalendar.cairo)
    }

    func testIdentity() {
        let source = makeSource(FakeCalendar(access: .granted))
        XCTAssertEqual(source.id, "context.eventkit")
        XCTAssertEqual(source.priority, 10)
        XCTAssertEqual(source.facet, .calendar)
    }

    func testReadsTodaysEventsInOrderAndMarksFormalOnes() async throws {
        let reader = FakeCalendar(access: .granted, stored: [
            entry("Group presentation", TestCalendar.date(29, 10)),
            entry("Gym", TestCalendar.date(29, 7)),
            entry("Lunch with Sara", TestCalendar.date(29, 13)),
            entry("Wedding", TestCalendar.date(30, 18)),
        ])

        let contribution = try await makeSource(reader).contribute(for: day)

        XCTAssertEqual(contribution, .events([
            event("Gym", TestCalendar.date(29, 7), formal: false),
            event("Group presentation", TestCalendar.date(29, 10), formal: true),
            event("Lunch with Sara", TestCalendar.date(29, 13), formal: false),
        ]))
    }

    func testAnEmptyDayGivesNoEvents() async throws {
        let contribution = try await makeSource(FakeCalendar(access: .granted)).contribute(for: day)
        XCTAssertEqual(contribution, .events([]))
    }

    func testAsksForAccessOnFirstUse() async throws {
        let reader = FakeCalendar(access: .notDetermined, grantOnRequest: true, stored: [
            entry("Viva", TestCalendar.date(29, 9)),
        ])
        let source = makeSource(reader)

        let isAvailable = await source.isAvailable()

        XCTAssertTrue(isAvailable)
        let contribution = try await source.contribute(for: day)

        XCTAssertEqual(reader.accessRequests, 1)
        XCTAssertEqual(contribution, .events([event("Viva", TestCalendar.date(29, 9), formal: true)]))
    }

    func testDeniedCalendarMakesTheSourceUnavailableAndReadsNothing() async {
        let reader = FakeCalendar(access: .denied, stored: [
            entry("Interview", TestCalendar.date(29, 11)),
        ])
        let source = makeSource(reader)

        let isAvailable = await source.isAvailable()

        XCTAssertFalse(isAvailable)
        await assertThrows(.calendarDenied) {
            _ = try await source.contribute(for: day)
        }
        XCTAssertEqual(reader.reads, 0)
        XCTAssertEqual(reader.accessRequests, 0)
    }

    func testRefusingTheFirstRequestIsReportedAndReadsNothing() async {
        let reader = FakeCalendar(access: .notDetermined, grantOnRequest: false)
        let source = makeSource(reader)

        await assertThrows(.calendarDenied) {
            _ = try await source.contribute(for: day)
        }
        XCTAssertEqual(reader.accessRequests, 1)
        XCTAssertEqual(reader.reads, 0)
        let isAvailable = await source.isAvailable()
        XCTAssertFalse(isAvailable)
    }
}
