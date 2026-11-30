import Foundation

public enum TransportMode: String, CaseIterable, Codable, Sendable {
    case walking
    case publicTransport
    case car
}

public enum ComfortPriority: String, CaseIterable, Codable, Sendable {
    case normal
    case high
}

/// The filters the user sets for the day (FR-10).
public struct DailyFilters: Equatable, Codable, Sendable {
    /// `.car` puts no limit on shoes.
    public var transport: TransportMode
    public var comfortPriority: ComfortPriority
    /// When set, this level replaces the formality worked out from the calendar.
    public var formalityOverride: Int?

    public init(
        transport: TransportMode = .car,
        comfortPriority: ComfortPriority = .normal,
        formalityOverride: Int? = nil
    ) {
        self.transport = transport
        self.comfortPriority = comfortPriority
        self.formalityOverride = formalityOverride
    }
}
