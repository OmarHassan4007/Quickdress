import Foundation
import Observation
import QuickdressCore

/// The Filters screen: the day's transport mode, comfort priority and formality override (FR-10).
/// Changes stay in a draft until Apply, so closing the sheet changes nothing.
@MainActor
@Observable
final class FiltersViewModel {
    var draft: DailyFilters
    private(set) var saved: DailyFilters

    @ObservationIgnored private var preferences: any PreferencesStore

    init(preferences: any PreferencesStore) {
        self.preferences = preferences
        saved = preferences.filters
        draft = preferences.filters
    }

    var hasChanges: Bool { draft != saved }

    /// Saves the draft. Returns true when something changed, so Today knows to choose again.
    @discardableResult
    func apply() -> Bool {
        guard hasChanges else { return false }
        preferences.filters = draft
        saved = draft
        return true
    }

    /// Back to the defaults: by car, normal comfort, formality from the calendar.
    func reset() {
        draft = DailyFilters()
    }
}
