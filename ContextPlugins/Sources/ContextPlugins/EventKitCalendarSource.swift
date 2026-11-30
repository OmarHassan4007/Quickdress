import EventKit
import Foundation
import QuickdressCore

enum CalendarAccess: Equatable {
    case notDetermined
    case granted
    case denied
}

struct CalendarEntry: Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
}

@MainActor
protocol CalendarReading: AnyObject {
    var access: CalendarAccess { get }
    func requestAccess() async -> Bool
    func entries(from start: Date, to end: Date) -> [CalendarEntry]
}

@MainActor
final class EventStoreReader: CalendarReading {
    private let store = EKEventStore()

    var access: CalendarAccess {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .fullAccess { return .granted }
        if status == .notDetermined { return .notDetermined }
        return .denied
    }

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    func entries(from start: Date, to end: Date) -> [CalendarEntry] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map { event in
            CalendarEntry(
                id: event.eventIdentifier ?? UUID().uuidString,
                title: event.title ?? "",
                start: event.startDate ?? start,
                end: event.endDate ?? event.startDate ?? start
            )
        }
    }
}

@MainActor
public final class EventKitCalendarSource: ContextSource {
    public let id = "context.eventkit"
    public let priority = 10
    public let facet = ContextFacet.calendar

    private let reader: any CalendarReading
    private let calendar: Calendar

    public convenience init() {
        self.init(reader: EventStoreReader(), calendar: .current)
    }

    init(reader: any CalendarReading, calendar: Calendar) {
        self.reader = reader
        self.calendar = calendar
    }

    public func isAvailable() async -> Bool {
        reader.access != .denied
    }

    public func contribute(for date: Date) async throws -> ContextContribution {
        if reader.access == .notDetermined {
            _ = await reader.requestAccess()
        }
        guard reader.access == .granted else { throw ContextSourceError.calendarDenied }
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return .events([]) }
        let events = reader.entries(from: start, to: end)
            .sorted { $0.start < $1.start }
            .map { entry in
                CalendarEvent(
                    id: entry.id,
                    title: entry.title,
                    start: entry.start,
                    end: entry.end,
                    isTaggedFormal: FormalityKeywords.isFormal(entry.title)
                )
            }
        return .events(events)
    }
}
