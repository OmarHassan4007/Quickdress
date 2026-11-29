import Foundation

public enum TransportMode: String, CaseIterable, Codable, Sendable {
    case walking
    case publicTransport
    case car
}

public struct DailyFilters: Equatable, Codable, Sendable {
    public var transportMode: TransportMode
    public var comfortPriority: Bool
    public var formalityOverride: Int?

    public init(transportMode: TransportMode = .car, comfortPriority: Bool = false, formalityOverride: Int? = nil) {
        self.transportMode = transportMode
        self.comfortPriority = comfortPriority
        self.formalityOverride = formalityOverride
    }
}

public struct Forecast: Equatable, Codable, Sendable {
    public var apparentTemp: Double
    public var rainChance: Double
    public var fetchedAt: Date

    public init(apparentTemp: Double, rainChance: Double, fetchedAt: Date) {
        self.apparentTemp = apparentTemp
        self.rainChance = rainChance
        self.fetchedAt = fetchedAt
    }

    public static func targetWarmth(forApparentTemperature temperature: Double?) -> Int {
        guard let temperature else { return 3 }
        if temperature >= 30 { return 1 }
        if temperature >= 24 { return 2 }
        if temperature >= 17 { return 3 }
        if temperature >= 10 { return 4 }
        return 5
    }
}

public struct CalendarEvent: Equatable, Codable, Sendable {
    public var title: String
    public var start: Date
    public var isFormal: Bool

    public init(title: String, start: Date, isFormal: Bool) {
        self.title = title
        self.start = start
        self.isFormal = isFormal
    }
}

public struct DailyContext: Equatable, Sendable {
    public var date: Date
    public var forecast: Forecast?
    public var events: [CalendarEvent]
    public var filters: DailyFilters
    public var formality: Int

    public init(
        date: Date,
        forecast: Forecast? = nil,
        events: [CalendarEvent] = [],
        filters: DailyFilters = DailyFilters(),
        formality: Int = 2
    ) {
        self.date = date
        self.forecast = forecast
        self.events = events
        self.filters = filters
        self.formality = formality
    }

    public var targetWarmth: Int {
        Forecast.targetWarmth(forApparentTemperature: forecast?.apparentTemp)
    }

    public var needsOuterwear: Bool {
        guard let forecast else { return false }
        return forecast.apparentTemp < 17 || forecast.rainChance >= 0.5
    }
}
