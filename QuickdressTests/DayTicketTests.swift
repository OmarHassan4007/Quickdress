import XCTest
import QuickdressCore
@testable import Quickdress

/// The words on the day ticket and the reason line (FR-08, FR-10, FR-11).
final class DayTicketTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo") ?? .current
        return calendar
    }()

    private func at(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour)) ?? Date()
    }

    func testTheDesignSpecificationExample() {
        let context = DailyContext(
            date: at(6, 7),
            forecast: Forecast(date: at(6, 7), averageApparentTemperature: 21, precipitationChance: 0.1),
            events: [CalendarEvent(id: "1", title: "Group presentation", start: at(6, 10), end: at(6, 11), isTaggedFormal: true)],
            filters: DailyFilters(transport: .publicTransport),
            formality: 4
        )

        let ticket = DayTicket(context: context, calendar: calendar)

        XCTAssertEqual(ticket.stamp, "06 NOV")
        XCTAssertEqual(ticket.lines, [
            .init(name: "Weather", value: "21°, 10% rain"),
            .init(name: "10:00", value: "Group presentation: smart"),
            .init(name: "Travel", value: "Transit"),
        ])
        XCTAssertEqual(ticket.reason, "No jacket needed. Smart for your 10:00 Group presentation.")
        XCTAssertEqual(ticket.notes, [])
    }

    func testNoForecastYetSaysSo() {
        let ticket = DayTicket(context: DailyContext(date: at(30, 7)), calendar: calendar)
        XCTAssertEqual(ticket.lines.first, .init(name: "Weather", value: "no forecast"))
        XCTAssertEqual(ticket.lines.last, .init(name: "Travel", value: "Car"))
        XCTAssertEqual(ticket.reason, "Nothing formal on today.")
    }

    func testRainCallsForAJacket() {
        let context = DailyContext(
            date: at(30, 7),
            forecast: Forecast(date: at(30, 7), averageApparentTemperature: 25, precipitationChance: 0.6)
        )
        XCTAssertEqual(DayTicket(context: context, calendar: calendar).reason, "Take a jacket, rain is likely. Nothing formal on today.")
    }

    func testDegradedContextShowsTheOfflineNote() {
        let saved = DailyContext(
            date: at(30, 7),
            forecast: Forecast(date: at(30, 7), averageApparentTemperature: 12, precipitationChance: 0),
            isDegraded: true
        )
        XCTAssertEqual(DayTicket(context: saved, calendar: calendar).notes, ["Offline: using saved weather"])
        XCTAssertEqual(DayTicket(context: saved, calendar: calendar).reason, "Take a jacket, it's cool out. Nothing formal on today.")

        let nothing = DailyContext(date: at(30, 7), isDegraded: true)
        XCTAssertEqual(DayTicket(context: nothing, calendar: calendar).notes, ["Offline: outfit ignores the weather"])
    }

    func testFormalityOverrideIsExplained() {
        let context = DailyContext(date: at(30, 7), filters: DailyFilters(formalityOverride: 4), formality: 4)
        XCTAssertEqual(DayTicket(context: context, calendar: calendar).reason, "Dressed smart, as you set it.")
    }

    func testMissingPhrase() {
        XCTAssertEqual([Slot.top, .bottom, .shoes].missingPhrase, "a top, a bottom and a pair of shoes")
        XCTAssertEqual([Slot.shoes].missingPhrase, "a pair of shoes")
    }

    func testEachFailedSourceGetsItsOwnNote() {
        let context = DailyContext(
            date: at(30, 7),
            forecast: Forecast(date: at(30, 7), averageApparentTemperature: 20, precipitationChance: 0),
            isDegraded: true
        )
        XCTAssertEqual(DayTicket(context: context, degraded: [.calendar], calendar: calendar).notes,
                       ["No calendar: formality from your filters"], "Fresh weather, no calendar: only the calendar note")
        XCTAssertEqual(DayTicket(context: context, degraded: [.weather, .calendar], calendar: calendar).notes,
                       ["Offline: using saved weather", "No calendar: formality from your filters"])
    }
}
