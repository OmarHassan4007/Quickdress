import XCTest

/// End-to-end tests of the Sprint 1 user stories, driven through the real screens.
/// The app runs with `-uiTesting`: an empty wardrobe in memory, and a test photo source
/// instead of Apple's camera and photo picker, which run outside the app.
final class QuickdressUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
    }

    // MARK: Helpers

    /// The app opens on Today; the Sprint 1 stories start on the Wardrobe tab.
    private func launchOnWardrobe() {
        app.launch()
        let tab = app.tabBars.buttons["Wardrobe"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
    }

    private func checkInNavyCoat() {
        if app.buttons["Check in your first piece"].exists {
            app.buttons["Check in your first piece"].tap()
        } else {
            app.buttons["Check in a piece"].tap()
        }
        app.buttons["capture.uitest"].tap()
        let save = app.navigationBars.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), "The New item screen opens with the photo")
        XCTAssertFalse(save.isEnabled, "Save is off until every answer is set")
        app.buttons["Outerwear"].tap()
        app.buttons["Navy"].tap()
        app.swipeUp()
        app.buttons["Winter"].tap()
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.buttons["item.1"].waitForExistence(timeout: 5), "The item is in the wardrobe as No. 001")
    }

    // MARK: Tests

    /// TC-01 (FR-01, FR-02): add an item from a photo and save its details.
    func testAddAnItemFromAPhoto() {
        launchOnWardrobe()
        XCTAssertTrue(app.staticTexts["Nothing checked in yet"].waitForExistence(timeout: 5))
        checkInNavyCoat()
        app.buttons["item.1"].tap()
        XCTAssertTrue(app.staticTexts["Outerwear"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Navy"].exists)
        XCTAssertTrue(app.staticTexts["Winter"].exists)
    }

    /// TC-02 (FR-01): cancelling a new item keeps nothing.
    func testCancellingANewItemKeepsNothing() {
        launchOnWardrobe()
        app.buttons["Check in your first piece"].tap()
        app.buttons["capture.uitest"].tap()
        let cancel = app.navigationBars.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        cancel.tap()
        app.buttons["Discard"].tap()
        XCTAssertTrue(app.staticTexts["Nothing checked in yet"].waitForExistence(timeout: 5))
    }

    /// TC-03 (FR-03): edit an item, then delete it.
    func testEditThenDeleteAnItem() {
        launchOnWardrobe()
        checkInNavyCoat()
        app.buttons["item.1"].tap()

        app.buttons["Edit or delete"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.staticTexts["Edit item"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Retake"].exists, "Editing keeps the saved photo")
        app.buttons["Top"].tap()
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Top"].waitForExistence(timeout: 3), "The detail page shows the edit at once")

        app.buttons["Edit or delete"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete this piece?"].waitForExistence(timeout: 3))
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing checked in yet"].waitForExistence(timeout: 5))
    }

    /// TC-04 (FR-04): filter the grid by category, then by season and warmth.
    func testFilterByCategorySeasonAndWarmth() {
        app.launchArguments.append("-sampleWardrobe")
        launchOnWardrobe()
        XCTAssertTrue(app.buttons["item.9"].waitForExistence(timeout: 5), "Nine sample pieces")

        app.buttons["Shoes"].tap()
        XCTAssertTrue(app.buttons["item.7"].exists)
        XCTAssertFalse(app.buttons["item.1"].exists)
        app.buttons["All"].tap()

        app.buttons["Filter by season, warmth, formality and comfort"].tap()
        app.buttons["Winter"].tap()
        XCTAssertTrue(app.buttons["Show 4 pieces"].waitForExistence(timeout: 3))
        app.buttons["Warmth: High, 4-5"].tap()
        XCTAssertTrue(app.buttons["Show 1 piece"].exists)
        app.buttons["Show 1 piece"].tap()

        XCTAssertTrue(app.buttons["item.6"].waitForExistence(timeout: 3), "Only the grey winter coat is left")
        XCTAssertFalse(app.buttons["item.2"].exists)

        app.buttons["Remove filter: Warmth High"].tap()
        XCTAssertTrue(app.buttons["item.2"].waitForExistence(timeout: 3), "Removing the warmth filter brings back the other winter pieces")
    }

    /// TC-05 (FR-05 to FR-07, FR-09): Today shows an outfit; swap a piece, ask for a new one, wear it.
    func testTodaysOutfitSwapNewOutfitAndWear() {
        app.launchArguments.append("-sampleWardrobe")
        app.launch()
        XCTAssertTrue(app.buttons["today.ticket"].waitForExistence(timeout: 5), "Today opens first with the day ticket")
        for slot in ["top", "bottom", "shoes"] {
            XCTAssertTrue(app.buttons["today.\(slot)"].exists, "The outfit has a \(slot)")
        }

        let top = app.buttons["today.top"]
        let before = top.label
        top.tap()
        XCTAssertTrue(app.staticTexts["Swap the top"].waitForExistence(timeout: 3))
        // The real filters run now, and the season decides how many sample tops fit today:
        // in winter only one does, so there may be nothing to swap in.
        let option = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'swap.'")).firstMatch
        if option.waitForExistence(timeout: 2) {
            option.tap()
            XCTAssertTrue(app.buttons["Wear this"].waitForExistence(timeout: 3))
            XCTAssertNotEqual(app.buttons["today.top"].label, before, "The swapped top is shown")
        } else {
            XCTAssertTrue(app.staticTexts["Nothing else in your wardrobe fits this slot today."].exists)
            app.swipeDown(velocity: .fast)
            XCTAssertTrue(app.buttons["Wear this"].waitForExistence(timeout: 3))
        }

        app.buttons["New outfit"].tap()
        XCTAssertTrue(app.buttons["today.top"].waitForExistence(timeout: 3))

        app.buttons["Wear this"].tap()
        XCTAssertTrue(app.buttons["Worn today"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Worn today"].isEnabled)
        XCTAssertFalse(app.buttons["New outfit"].exists)
    }

    /// TC-06 (NFR-04): with an empty wardrobe, Today asks for the missing pieces.
    func testEmptyWardrobeAsksForPiecesOnToday() {
        app.launch()
        XCTAssertTrue(app.staticTexts["Not enough to dress you yet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add what's missing"].exists)
    }

    /// TC-07 (FR-10): set today's filters; the ticket shows the new transport mode.
    func testFiltersChangeTheDayTicket() {
        app.launchArguments.append("-sampleWardrobe")
        app.launch()
        let ticket = app.buttons["today.ticket"]
        XCTAssertTrue(ticket.waitForExistence(timeout: 5))
        XCTAssertTrue(ticket.label.contains("Car"), "By car is the default")

        app.buttons["today.filters"].tap()
        XCTAssertTrue(app.staticTexts["Today's filters"].waitForExistence(timeout: 3))
        app.buttons["On foot"].tap()
        app.buttons["Formality 4 of 5"].tap()
        app.buttons["Apply"].tap()

        XCTAssertTrue(app.buttons["today.ticket"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["today.ticket"].label.contains("On foot"))
        XCTAssertTrue(app.staticTexts["Dressed smart, as you set it."].exists)
    }

    /// TC-08 (FR-22, NFR-02): AI suggestions are off until the user turns them on, under the consent text.
    func testSettingsShowConsentBeforeAI() {
        app.launch()
        let settings = app.buttons["today.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()

        XCTAssertTrue(app.staticTexts["settings.consentText"].waitForExistence(timeout: 3))
        let ai = app.switches["settings.ai"]
        XCTAssertEqual(ai.value as? String, "0", "Off by default")
        ai.switches.firstMatch.tap()
        XCTAssertEqual(ai.value as? String, "1")

        let stepper = app.steppers["settings.noRepeat"]
        XCTAssertEqual(stepper.value as? String, "7 days")
        stepper.buttons.element(boundBy: 1).tap() // the + half; iOS 26 gives it no "Increment" label
        XCTAssertEqual(stepper.value as? String, "8 days")
    }
}
