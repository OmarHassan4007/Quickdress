import Foundation

/// Everything the engine needs to know about one day: weather, events, filters and the
/// formality level worked out from them. Built by `ContextBuilder`.
public struct DailyContext: Equatable, Sendable {
    public var date: Date
    public var season: Season
    /// Nil when no source answered and no saved forecast was recent enough.
    public var forecast: Forecast?
    /// Empty when calendar access is denied or nothing is scheduled.
    public var events: [CalendarEvent]
    public var filters: DailyFilters
    /// The day's formality level, 1 to 5.
    public var formality: Int
    /// True when `ContextBuilder` had to fall back to a saved or default value. The Today screen shows a badge.
    public var isDegraded: Bool

    public init(
        date: Date,
        season: Season? = nil,
        forecast: Forecast? = nil,
        events: [CalendarEvent] = [],
        filters: DailyFilters = DailyFilters(),
        formality: Int = 2,
        isDegraded: Bool = false
    ) {
        self.date = date
        self.season = season ?? Season.current(on: date)
        self.forecast = forecast
        self.events = events
        self.filters = filters
        self.formality = formality
        self.isDegraded = isDegraded
    }
}
