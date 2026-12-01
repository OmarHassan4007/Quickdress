import Foundation
import Observation
import QuickdressCore

/// The Filters screen: transport mode, comfort priority and formality override (FR-10).
/// Changes stay in a draft until Apply, so closing the sheet changes nothing.
@MainActor
@Observable
final class FiltersViewModel {
    var draft: DailyFilters
    private(set) var saved: DailyFilters

    @ObservationIgnored private let settings: SettingsManager

    init(settings: SettingsManager) {
        self.settings = settings
        saved = settings.filters
        draft = settings.filters
    }

    convenience init(preferences: any PreferencesStore) {
        self.init(settings: SettingsManager(preferences: preferences, bus: EventBus()))
    }

    var hasChanges: Bool { draft != saved }

    /// Saves the draft. Returns true when something changed, so Today knows to choose again.
    @discardableResult
    func apply() -> Bool {
        guard hasChanges else { return false }
        settings.filters = draft
        saved = draft
        return true
    }

    /// Back to the defaults: by car, normal comfort, formality from the calendar.
    func reset() {
        draft = DailyFilters()
    }
}
