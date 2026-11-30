import Foundation

/// The day's weather, reduced to what the outfit rules use (FR-08).
public struct Forecast: Equatable, Codable, Sendable {
    /// The day the forecast is for.
    public var date: Date
    /// Average apparent ("feels-like") temperature between 08:00 and 20:00, in °C.
    public var averageApparentTemperature: Double
    /// Chance of rain from 0 to 1.
    public var precipitationChance: Double
    /// When the forecast was fetched. `ContextBuilder` reuses a saved forecast only if it is under 12 hours old.
    public var fetchedAt: Date

    public init(
        date: Date,
        averageApparentTemperature: Double,
        precipitationChance: Double,
        fetchedAt: Date = .now
    ) {
        self.date = date
        self.averageApparentTemperature = averageApparentTemperature
        self.precipitationChance = precipitationChance
        self.fetchedAt = fetchedAt
    }
}
