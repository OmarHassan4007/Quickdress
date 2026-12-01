import Foundation
import QuickdressCore

/// In-memory preferences used by tests and previews. The production app registers
/// `UserDefaultsPreferencesStore` so settings survive relaunches.
@MainActor
final class StandInPreferencesStore: PreferencesStore {
    let id = "preferences.standin"
    var filters = DailyFilters()
    var noRepeatDays = 7
    var aiConsent = false
    var lastForecast: Forecast?
}
