//
//  TravelsEntryScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #478: iPad reaches Travels from Activity and can move selected rows into a trip.
//  S1–S5 are the contract in the issue.
//

import XCTest

final class TravelsEntryScenarioTests: TravelScenarioSteps {

    @MainActor
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    @MainActor
    func testS1_openTravelsAndTrip() throws {
        let app = launchWithoutTravels()
        addTravel(app, "Lisbon")
        openTrip(app, "Lisbon")
        hittable(app.buttons.matching(label("Add expense"))).tap()
        addHotelExpense(app)

        openTravels(app)
        openTrip(app, "Lisbon")
        XCTAssertTrue(total(app, "40.00", "1 expense").waitForExistence(timeout: 10), "the expense is not in the trip")
        shoot(app, "S1")
        let detail = isPad ? "IPadTripDetail" : "TravelDetail"
        try auditAccessibility(app, "S1", screens: "TravelDetail", detail, "Home", "Settings", "Activity")
    }

    @MainActor
    func testS2_addExpenseFromTrip() throws {
        try skipInDark()
        let app = launchWithoutTravels()
        addTravel(app, "Porto")
        closeTravels(app)
        // A form already open in the inspector must not swallow the trip.
        if isPad {
            app.buttons.matching(label("Add transaction")).firstMatch.tap()
            markDraft(app)
        }
        addExpense(app, to: "Porto")
        assertFreshForm(app, "the old form stayed")
        assertTripChosen(app, "Porto")
        shoot(app, "S2")
        scrollBackToAmount(app)

        if isPad {
            // Closing Travels without asking for anything keeps the draft …
            markDraft(app)
            openTravels(app)
            closeTravels(app)
            XCTAssertTrue(draftMarked(app), "closing Travels replaced the draft")
            // … and asking again for the same trip starts over.
            addExpense(app, to: "Porto")
            assertFreshForm(app, "the second request reused the form")
            assertTripChosen(app, "Porto")
            scrollBackToAmount(app)
        }

        addHotelExpense(app)
        openTravels(app)
        openTrip(app, "Porto")
        XCTAssertTrue(total(app, "40.00", "1 expense").waitForExistence(timeout: 10), "the new expense is not in the trip")
    }

    @MainActor
    func testS3_emptyStateAndCreate() throws {
        let app = launchWithoutTravels()
        shoot(app, "S3-empty")
        try auditAccessibility(app, "S3-empty", screens: isPad ? "TravelsEmptyPad" : "TravelsEmpty", "Home", "Settings", "Activity")

        addTravel(app, "Madrid")
        let row = app.buttons.matching(identifier: "travelRow").matching(label(containing: "Madrid")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the new trip is not listed")
        shoot(app, "S3")
        try auditAccessibility(app, "S3", screens: isPad ? "TravelsPad" : "Travels", "Home", "Settings", "Activity")
    }

    @MainActor
    func testS4_activityButton() throws {
        let app = launchApp()
        openTravels(app)
        closeTravels(app)
        XCTAssertTrue(app.navigationBars["Activity"].waitForExistence(timeout: 10), "not back on Activity")
        XCTAssertTrue(app.buttons.matching(label("Travels")).firstMatch.exists, "no Travels button")
        shoot(app, "S4")
        try auditAccessibility(app, "S4", screens: isPad ? "IPadLedger" : "ActivityDayHeader", "Activity", "Home", "Settings")
    }

    @MainActor
    func testS5_moveSelectionToTrip() throws {
        let app = launchWithoutTravels()
        addTravel(app, "Rome")
        closeTravels(app)

        let first = transactionRow(app, "Morning coffee")
        first.press(forDuration: 1)
        // iPad moves one row: XCUITest can't add a second to the Table's selection (⌘-click and
        // ⇧↓ both replace it, #478). The move code is shared, and iPhone moves two.
        let count = isPad ? 1 : 2
        let moved = isPad ? ("4.50", "1 expense") : ("17.49", "2 expenses")
        if isPad {
            // Long press → context menu; cancelling the picker leaves the row selected.
            cancelPickerFromContextMenu(app)
        } else {
            transactionRow(app, "Lunch at bistro").tap()
        }
        XCTAssertTrue(app.staticTexts["\(count) selected"].waitForExistence(timeout: 10), "the rows are not selected")
        let move = app.buttons.matching(label("Travel")).firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 10), "no Travel action for the selection")
        shoot(app, "S5-bar")
        try auditAccessibility(app, "S5-bar", screens: isPad ? "IPadLedger" : "SelectionBar", "Activity", "Home", "Settings")
        move.tap()
        XCTAssertTrue(app.navigationBars["Move to Travel"].waitForExistence(timeout: 10), "no trip picker")
        hittable(app.buttons.matching(identifier: "travelRow").matching(label(containing: "Rome"))).tap()
        XCTAssertTrue(app.navigationBars["Move to Travel"].waitForNonExistence(timeout: 10), "the picker stayed")

        openTravels(app)
        let tripRow = app.buttons.matching(identifier: "travelRow")
            .matching(NSPredicate(format: "label CONTAINS 'Rome' AND label CONTAINS %@", moved.1)).firstMatch
        XCTAssertTrue(tripRow.waitForExistence(timeout: 10), "the rows did not move")
        openTrip(app, "Rome")
        XCTAssertTrue(total(app, moved.0, moved.1).waitForExistence(timeout: 10), "the rows did not move")
        shoot(app, "S5")

        guard isPad else { return }
        // Portrait iPad shows the add form over a dimmed ledger, so the ledger is never narrower than
        // it is here; the bar's sideways-scrolling fallback is not exercised (a Limitation of #478).
        // The passes only run the largest text on iPhone, and the iPad bar is the new part.
        app.terminate()
        let large = launchApp(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        openActivity(large)
        transactionRow(large, "Morning coffee").press(forDuration: 1)
        cancelPickerFromContextMenu(large)
        let travel = large.buttons.matching(label("Travel")).firstMatch
        XCTAssertTrue(travel.waitForExistence(timeout: 10), "no Travel action at large text")
        shoot(large, "S5-bar-ax")
        // At this size the bar scrolls sideways: drag it from one of its own buttons until Travel can be tapped.
        let dragFrom = large.buttons.matching(label("Description")).firstMatch
        for _ in 0..<3 where !travel.isHittable { dragFrom.swipeLeft() }
        XCTAssertTrue(travel.isHittable, "Travel is out of reach at large text")
        travel.tap()
        XCTAssertTrue(large.navigationBars["Move to Travel"].waitForExistence(timeout: 10), "Travel does nothing at large text")
    }

    // MARK: - Steps

    /// The Travels list, open and empty.
    @MainActor
    private func launchWithoutTravels() -> XCUIApplication {
        let app = launchApp()
        openTravels(app)
        deleteAllTravels(app)
        return app
    }

    @MainActor
    private func closeTravels(_ app: XCUIApplication) {
        hittable(app.navigationBars["Travels"].buttons.matching(label("Close"))).tap()
        XCTAssertTrue(app.navigationBars["Travels"].waitForNonExistence(timeout: 10), "Travels stayed open")
    }

    /// From Activity: Travels → the trip → "Add expense", ending on a fresh add form.
    @MainActor
    private func addExpense(_ app: XCUIApplication, to trip: String) {
        openTravels(app)
        openTrip(app, trip)
        hittable(app.buttons.matching(label("Add expense"))).tap()
        XCTAssertTrue(app.navigationBars[trip].waitForNonExistence(timeout: 10), "the trip stayed open")
        XCTAssertTrue(app.navigationBars["Travels"].waitForNonExistence(timeout: 10), "Travels stayed open")
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "no add form")
    }

    /// A draft marker that needs no keyboard: typing into the form hung the iPad CI runs (#478),
    /// so the draft is the Income/Expense choice, which a new form always starts as Expense.
    @MainActor
    private func markDraft(_ app: XCUIApplication) {
        scrollBackToAmount(app)
        hittable(app.segmentedControls.buttons.matching(label("Income"))).tap()
        XCTAssertTrue(draftMarked(app), "the draft was not marked")
    }

    @MainActor
    private func draftMarked(_ app: XCUIApplication) -> Bool {
        let income = app.segmentedControls.buttons["Income"].firstMatch
        return income.waitForExistence(timeout: 5) && income.isSelected
    }

    /// A new form: Expense chosen, and an amount that reads empty or as its "0" placeholder.
    @MainActor
    private func assertFreshForm(_ app: XCUIApplication, _ message: String) {
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "no add form")
        let income = app.segmentedControls.buttons["Income"].firstMatch
        XCTAssertTrue(income.waitForExistence(timeout: 5), "\(message): no Income/Expense choice")
        XCTAssertFalse(income.isSelected, "\(message): still marked as Income")
        guard let text = amountField(app).value as? String else { return XCTFail("\(message): the amount is unreadable") }
        XCTAssertTrue(["", "0"].contains(text), "\(message): '\(text)'")
    }

    /// The new form's trip picker, which the form's own list may have to scroll to:
    /// on iPad the middle of the screen is the ledger.
    @MainActor
    private func assertTripChosen(_ app: XCUIApplication, _ trip: String) {
        let form = app.collectionViews.containing(NSPredicate(format: "identifier == 'categoryStrip'")).firstMatch
        scrollTo(app.buttons.matching(label(beginningWith: "Choose which one")).firstMatch, in: form)
        // The menu picker shows its choice beside the button, not in the button's label.
        let chosen = form.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", trip, trip)).firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 5), "trip not chosen")
    }

    @MainActor
    private func scrollBackToAmount(_ app: XCUIApplication) {
        let form = app.collectionViews.containing(NSPredicate(format: "identifier == 'categoryStrip'")).firstMatch
        let amount = amountField(app)
        scrollUntil(atMost: 15, drag: {
            form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                .press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
        }) { amount.exists && amount.isHittable }
    }

    /// From a trip's detail back to the screen under Travels.
    @MainActor
    private func closeTrip(_ app: XCUIApplication, _ trip: String) {
        hittable(app.navigationBars[trip].buttons.matching(label("Done"))).tap()
        closeTravels(app)
    }

    /// The trip detail's total card ("Total, -€40.00, 1 expense"): nothing behind the sheet reads so.
    @MainActor
    private func total(_ app: XCUIApplication, _ amount: String, _ count: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Total' AND label CONTAINS %@ AND label CONTAINS %@", amount, count))
            .firstMatch
    }

    /// A transaction on Activity: a ledger cell on iPad, a row button on iPhone.
    @MainActor
    private func transactionRow(_ app: XCUIApplication, _ note: String) -> XCUIElement {
        let row = isPad
            ? app.staticTexts[note].firstMatch
            : app.buttons.matching(label(containing: note)).firstMatch
        // At the largest text size the list builds a row only once it is scrolled near (#413).
        _ = row.waitForExistence(timeout: 10)
        // Dragged from mid-screen: the iPhone selection bar covers the lower third at large text.
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        XCTAssertTrue(scrollUntil(atMost: 12, drag: {
            middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.2)
        }) { row.exists && row.isHittable }, "no \(note) row in Activity")
        return row
    }

    @MainActor
    private func cancelPickerFromContextMenu(_ app: XCUIApplication) {
        hittable(app.buttons.matching(label("Move to Travel…"))).tap()
        XCTAssertTrue(app.navigationBars["Move to Travel"].waitForExistence(timeout: 10), "no trip picker")
        app.navigationBars["Move to Travel"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Move to Travel"].waitForNonExistence(timeout: 10), "the picker stayed")
    }
}
