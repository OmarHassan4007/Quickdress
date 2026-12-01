import Foundation
import QuickdressCore

/// Persists lightweight user preferences using UserDefaults.
@MainActor
public final class UserDefaultsPreferencesStore: PreferencesStore {
    public let id = "storage.userdefaults.preferences"

    private enum Key {
        static let filters = "quickdress.preferences.filters"
        static let noRepeatDays = "quickdress.preferences.noRepeatDays"
        static let aiConsent = "quickdress.preferences.aiConsent"
        static let lastForecast = "quickdress.preferences.lastForecast"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var filters: DailyFilters {
        get {
            guard let data = defaults.data(forKey: Key.filters),
                  let value = try? JSONDecoder().decode(DailyFilters.self, from: data) else {
                return DailyFilters()
            }
            return value
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: Key.filters)
        }
    }

    public var noRepeatDays: Int {
        get {
            guard defaults.object(forKey: Key.noRepeatDays) != nil else {
                return Self.defaultNoRepeatDays
            }
            return Self.clampNoRepeatDays(defaults.integer(forKey: Key.noRepeatDays))
        }
        set {
            defaults.set(Self.clampNoRepeatDays(newValue), forKey: Key.noRepeatDays)
        }
    }

    public var aiConsent: Bool {
        get { defaults.bool(forKey: Key.aiConsent) }
        set { defaults.set(newValue, forKey: Key.aiConsent) }
    }

    public var lastForecast: Forecast? {
        get {
            guard let data = defaults.data(forKey: Key.lastForecast) else { return nil }
            return try? JSONDecoder().decode(Forecast.self, from: data)
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: Key.lastForecast)
                return
            }
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: Key.lastForecast)
        }
    }

    private static func clampNoRepeatDays(_ value: Int) -> Int {
        min(max(value, Self.noRepeatDaysRange.lowerBound),
            Self.noRepeatDaysRange.upperBound)
    }
}
