import Foundation
import Observation
import QuickdressCore

/// The Settings screen: the no-repeat period (FR-09) and the AI suggestions switch (FR-22, NFR-02).
@MainActor
@Observable
final class SettingsViewModel {
    /// Supported no-repeat period (FR-09).
    static let noRepeatRange: ClosedRange<Int> = 0...30

    /// The one sentence the user reads before the AI switch can be turned on (NFR-02).
    static let consentText = String(localized: "When this is on, Quickdress may send Google's Gemini each candidate piece's category, colour, seasons and warmth, formality and comfort levels, with today's weather needs, formality and transport, but never your photos, event titles or location.")

    private(set) var noRepeatDays: Int
    private(set) var aiConsent: Bool

    @ObservationIgnored private let settings: SettingsManager

    init(settings: SettingsManager) {
        self.settings = settings
        noRepeatDays = settings.noRepeatDays
        aiConsent = settings.aiConsent
    }

    convenience init(preferences: any PreferencesStore, bus: EventBus) {
        self.init(settings: SettingsManager(preferences: preferences, bus: bus))
    }

    func setNoRepeatDays(_ days: Int) {
        settings.noRepeatDays = days
        noRepeatDays = settings.noRepeatDays
    }

    /// Saves the switch and publishes consentChanged only when it really changes.
    func setAIConsent(_ isOn: Bool) {
        guard isOn != aiConsent else { return }
        settings.aiConsent = isOn
        aiConsent = settings.aiConsent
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
