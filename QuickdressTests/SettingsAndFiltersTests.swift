import XCTest
import QuickdressCore
@testable import Quickdress

/// The Settings screen (FR-09, FR-22, NFR-02) and the Filters screen (FR-10) through their models.
@MainActor
final class SettingsAndFiltersTests: XCTestCase {
    private let preferences = StandInPreferencesStore()
    private let bus = EventBus()

    func testAIIsOffByDefault() {
        let model = SettingsViewModel(preferences: preferences, bus: bus)
        XCTAssertFalse(model.aiConsent)
        XCTAssertFalse(preferences.aiConsent)
    }

    func testTurningAIOnSavesItAndPublishesOnce() {
        var events: [AppEvent] = []
        bus.subscribe { events.append($0) }
        let model = SettingsViewModel(preferences: preferences, bus: bus)

        model.setAIConsent(true)
        model.setAIConsent(true)
        model.setAIConsent(false)

        XCTAssertFalse(preferences.aiConsent)
        XCTAssertEqual(events, [.consentChanged(isOn: true), .consentChanged(isOn: false)])
    }

    func testTheConsentTextNamesWhatIsSentAndWhatIsNot() {
        let text = SettingsViewModel.consentText
        for word in ["Gemini", "category", "colour", "photos", "event titles", "location"] {
            XCTAssertTrue(text.contains(word), "The consent sentence mentions \(word)")
        }
    }

    func testNoRepeatDaysDefaultToSevenAndStayInRange() {
        let model = SettingsViewModel(preferences: preferences, bus: bus)
        XCTAssertEqual(model.noRepeatDays, 7)
        XCTAssertEqual(model.noRepeatText, "7 days")

        model.setNoRepeatDays(45)
        XCTAssertEqual(model.noRepeatDays, 30)
        model.setNoRepeatDays(-3)
        XCTAssertEqual(model.noRepeatDays, 0)
        XCTAssertEqual(model.noRepeatText, "Off")
        model.setNoRepeatDays(1)
        XCTAssertEqual(model.noRepeatText, "1 day")
        XCTAssertEqual(preferences.noRepeatDays, 1)
    }

    func testFiltersStayADraftUntilApply() {
        let model = FiltersViewModel(preferences: preferences)
        model.draft.transport = .walking
        model.draft.formalityOverride = 4
        XCTAssertTrue(model.hasChanges)
        XCTAssertEqual(preferences.filters, DailyFilters(), "Nothing is saved before Apply")

        XCTAssertTrue(model.apply())

        XCTAssertEqual(preferences.filters, DailyFilters(transport: .walking, formalityOverride: 4))
        XCTAssertFalse(model.hasChanges)
        XCTAssertFalse(model.apply(), "Applying again changes nothing")
    }

    func testResetGoesBackToTheDefaults() {
        preferences.filters = DailyFilters(transport: .publicTransport, comfortPriority: .high, formalityOverride: 2)
        let model = FiltersViewModel(preferences: preferences)
        model.reset()
        XCTAssertEqual(model.draft, DailyFilters())
        XCTAssertTrue(model.hasChanges)
    }
}
