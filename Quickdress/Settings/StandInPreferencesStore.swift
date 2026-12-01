import Foundation
import QuickdressCore

/// Holds the filters and settings in memory until part D's `UserDefaultsPreferencesStore`
/// lands. Nothing here survives a relaunch. To switch, register D's store in
/// `QuickdressApp` instead of this one and delete this file.
@MainActor
final class StandInPreferencesStore: PreferencesStore {
    let id = "preferences.standin"
    var filters = DailyFilters()
    var noRepeatDays = 7
    var aiConsent = false
    var lastForecast: Forecast?
}
