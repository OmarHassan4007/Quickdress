import Foundation

public enum ContextFacet: String, CaseIterable, Codable, Sendable {
    case weather
    case calendar
}

/// What a source hands back. A weather source returns `.forecast`, a calendar source `.events`.
public enum ContextContribution: Equatable, Sendable {
    case forecast(Forecast)
    case events([CalendarEvent])
}

/// Where the day's weather or events come from (FR-08, FR-11).
/// `ContextBuilder` tries the sources for a facet from the highest priority down and uses
/// the first one that answers within 3 seconds.
public protocol ContextSource: Plugin {
    var facet: ContextFacet { get }
    /// False when the source cannot work now, for example when permission was denied.
    func isAvailable() async -> Bool
    func contribute(for date: Date) async throws -> ContextContribution
}
