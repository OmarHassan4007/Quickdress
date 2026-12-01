import Foundation
import Observation
import QuickdressCore

/// The Settings screen: the no-repeat period (FR-09) and the AI suggestions switch (FR-22, NFR-02).
/// Part D's `SettingsManager` can take over the saving later; the screen only needs these calls.
@MainActor
@Observable
final class SettingsViewModel {
    /// Days a worn outfit is not suggested again (Design Specification, SettingsManager).
    static let noRepeatRange = 0...30

    /// The one sentence the user reads before the AI switch can be turned on (NFR-02).
    static let consentText = String(localized: """
    When this is on, Quickdress may send Google's Gemini each candidate piece's category, colour, \
    seasons and warmth, formality and comfort levels, with today's weather needs, formality and \
    transport, but never your photos, event titles or location.
    """)

    private(set) var noRepeatDays: Int
    private(set) var aiConsent: Bool

    @ObservationIgnored private var preferences: any PreferencesStore
    @ObservationIgnored private let bus: EventBus

    init(preferences: any PreferencesStore, bus: EventBus) {
        self.preferences = preferences
        self.bus = bus
        noRepeatDays = min(max(preferences.noRepeatDays, Self.noRepeatRange.lowerBound), Self.noRepeatRange.upperBound)
        aiConsent = preferences.aiConsent
    }

    func setNoRepeatDays(_ days: Int) {
        let clamped = min(max(days, Self.noRepeatRange.lowerBound), Self.noRepeatRange.upperBound)
        noRepeatDays = clamped
        preferences.noRepeatDays = clamped
    }

    /// Saves the switch and tells the recommenders (`consentChanged`), only when it really changed.
    func setAIConsent(_ isOn: Bool) {
        guard isOn != aiConsent else { return }
        aiConsent = isOn
        preferences.aiConsent = isOn
        bus.publish(.consentChanged(isOn: isOn))
    }

    /// "7 days", "1 day", or "Off" for 0.
    var noRepeatText: String {
        switch noRepeatDays {
        case 0: return String(localized: "Off")
        case 1: return String(localized: "1 day")
        default: return String(localized: "\(noRepeatDays) days")
        }
    }
}
