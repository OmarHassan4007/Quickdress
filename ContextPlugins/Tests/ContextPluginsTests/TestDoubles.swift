import CoreLocation
import Foundation
import QuickdressCore
import XCTest
@testable import ContextPlugins

enum TestCalendar {
    static let cairo: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo") ?? .current
        return calendar
    }()

    static func date(_ day: Int, _ hour: Int, minute: Int = 0) -> Date {
        cairo.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)) ?? Date()
    }
}

@MainActor
final class FakeLocation: LocationProviding {
    var isDenied = false
    var location: CLLocation? = CLLocation(latitude: 30.04443, longitude: 31.23571)
    private(set) var requests = 0

    func approximateLocation() async -> CLLocation? {
        requests += 1
        return location
    }
}

final class FakeHTTP: HTTPClient, @unchecked Sendable {
    var statusCode = 200
    var body = Data()
    private(set) var requestedURLs: [URL] = []

    func fetch(_ url: URL) async throws -> (Data, URLResponse) {
        requestedURLs.append(url)
        let response: URLResponse = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil) ?? URLResponse()
        return (body, response)
    }
}

@MainActor
final class FakeCalendar: CalendarReading {
    var access: CalendarAccess
    var grantOnRequest: Bool
    var stored: [CalendarEntry]
    private(set) var accessRequests = 0
    private(set) var reads = 0

    init(access: CalendarAccess, grantOnRequest: Bool = true, stored: [CalendarEntry] = []) {
        self.access = access
        self.grantOnRequest = grantOnRequest
        self.stored = stored
    }

    func requestAccess() async -> Bool {
        accessRequests += 1
        access = grantOnRequest ? .granted : .denied
        return grantOnRequest
    }

    func entries(from start: Date, to end: Date) -> [CalendarEntry] {
        reads += 1
        return stored.filter { $0.start >= start && $0.start < end }
    }
}

@MainActor
func assertThrows(
    _ expected: ContextSourceError,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ body: () async throws -> Void
) async {
    do {
        try await body()
        XCTFail("expected \(expected) to be thrown", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? ContextSourceError, expected, file: file, line: line)
    }
}

/// A calendar entry lasting an hour, with its title as its ID.
func entry(_ title: String, _ start: Date) -> CalendarEntry {
    CalendarEntry(id: title, title: title, start: start, end: start.addingTimeInterval(3600))
}

/// The event `EventKitCalendarSource` should make from `entry(title, start)`.
func event(_ title: String, _ start: Date, formal: Bool) -> CalendarEvent {
    CalendarEvent(id: title, title: title, start: start, end: start.addingTimeInterval(3600), isTaggedFormal: formal)
}
