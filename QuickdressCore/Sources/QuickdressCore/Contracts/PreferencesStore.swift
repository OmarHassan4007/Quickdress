import Foundation

/// Small settings that survive a relaunch (FR-09, FR-10, FR-22).
@MainActor
public protocol PreferencesStore: Plugin {
    var filters: DailyFilters { get set }
    /// Days an outfit is not repeated after it is worn. Default 7, range 0 to 30.
    var noRepeatDays: Int { get set }
    /// Off by default. Turned on only after the user has read what is sent (NFR-02).
    var aiConsent: Bool { get set }
    /// The last forecast any source returned, kept for offline use (NFR-03).
    var lastForecast: Forecast? { get set }
}

extension PreferencesStore {
    public static var noRepeatDaysRange: ClosedRange<Int> { 0...30 }
    public static var defaultNoRepeatDays: Int { 7 }
}
