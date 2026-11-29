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
            CalendarEntry(title: "Group presentation", start: TestCalendar.date(29, 10)),
            CalendarEntry(title: "Gym", start: TestCalendar.date(29, 7)),
            CalendarEntry(title: "Lunch with Sara", start: TestCalendar.date(29, 13)),
            CalendarEntry(title: "Wedding", start: TestCalendar.date(30, 18)),
        ])

        let contribution = try await makeSource(reader).contribute(for: day)

        XCTAssertEqual(contribution, .events([
            CalendarEvent(title: "Gym", start: TestCalendar.date(29, 7), isFormal: false),
            CalendarEvent(title: "Group presentation", start: TestCalendar.date(29, 10), isFormal: true),
            CalendarEvent(title: "Lunch with Sara", start: TestCalendar.date(29, 13), isFormal: false),
        ]))
    }

    func testAnEmptyDayGivesNoEvents() async throws {
        let contribution = try await makeSource(FakeCalendar(access: .granted)).contribute(for: day)
        XCTAssertEqual(contribution, .events([]))
    }

    func testAsksForAccessOnFirstUse() async throws {
        let reader = FakeCalendar(access: .notDetermined, grantOnRequest: true, stored: [
            CalendarEntry(title: "Viva", start: TestCalendar.date(29, 9)),
        ])
        let source = makeSource(reader)

        XCTAssertTrue(source.isAvailable())
        let contribution = try await source.contribute(for: day)

        XCTAssertEqual(reader.accessRequests, 1)
        XCTAssertEqual(contribution, .events([CalendarEvent(title: "Viva", start: TestCalendar.date(29, 9), isFormal: true)]))
    }

    func testDeniedCalendarMakesTheSourceUnavailableAndReadsNothing() async {
        let reader = FakeCalendar(access: .denied, stored: [
            CalendarEntry(title: "Interview", start: TestCalendar.date(29, 11)),
        ])
        let source = makeSource(reader)

        XCTAssertFalse(source.isAvailable())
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
        XCTAssertFalse(source.isAvailable())
    }
}
