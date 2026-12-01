import Foundation

/// Coordinates the settings used by the outfit engine and publishes consent changes.
@MainActor
public final class SettingsManager {
    private var preferences: any PreferencesStore
    private let bus: EventBus
    private static let noRepeatDaysRange: ClosedRange<Int> = 0...30

    public init(preferences: any PreferencesStore, bus: EventBus) {
        self.preferences = preferences
        self.bus = bus
    }

    /// The daily filters selected by the user (FR-10).
    public var filters: DailyFilters {
        get { preferences.filters }
        set { preferences.filters = newValue }
    }

    /// Number of days an outfit combination is excluded after being worn (FR-09).
    /// The supported range is 0...30; the default is 7.
    public var noRepeatDays: Int {
        get {
            min(
                max(preferences.noRepeatDays, Self.noRepeatDaysRange.lowerBound),
                Self.noRepeatDaysRange.upperBound
            )
        }
        set {
            preferences.noRepeatDays = min(
                max(newValue, Self.noRepeatDaysRange.lowerBound),
                Self.noRepeatDaysRange.upperBound
            )
        }
    }

    /// External AI suggestions are opt-in and default to off (FR-22, NFR-02).
    public var aiConsent: Bool {
        get { preferences.aiConsent }
        set {
            guard preferences.aiConsent != newValue else { return }
            preferences.aiConsent = newValue
            bus.publish(.consentChanged(isOn: newValue))
        }
    }
}
