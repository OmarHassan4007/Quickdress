import Foundation

public enum ContextFacet: String, CaseIterable, Sendable {
    case weather
    case calendar
}

public enum ContextContribution: Equatable, Sendable {
    case forecast(Forecast)
    case events([CalendarEvent])
}

@MainActor
public protocol ContextSource: Plugin {
    var facet: ContextFacet { get }
    func isAvailable() -> Bool
    func contribute(for date: Date) async throws -> ContextContribution
}
