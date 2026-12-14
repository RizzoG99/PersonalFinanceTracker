//
//  TravelExpenseEditScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #469: tapping an expense inside a trip opens its edit form on top of the trip, from the
//  Travels list and from the Activity trip row. S1–S5 are the contract in the issue.
//  iPad has no Travels button: its only route is What's New, pinned by `-whatsNewTravelsFixture`.
//

import XCTest

final class TravelExpenseEditScenarioTests: ScenarioTestCase {

    @MainActor
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    @MainActor
    func testS1_expenseOpensOnTopOfTrip() throws {
        let (app, _) = launchWithTrip("Trip S1")
        openExpense(app)
        let name = app.textFields.matching(NSPredicate(format: "value == 'Hotel'")).firstMatch
        XCTAssertTrue(name.exists, "the editor is not the Hotel expense's")
        // Read unfocused: the field shows the formatted amount, whatever the separators.
        let amount = amountField(app).value as? String ?? ""
        XCTAssertEqual(amount.filter(\.isNumber), "4000", "the editor shows \(amount)")
        shoot(app, "S1")
        let editor = isPad ? "IPadTripExpenseEditor" : "TripExpenseEditor"
        try auditAccessibility(app, "S1", screens: "TripExpenseEditor", editor, "AddTransaction", "Home", "Settings", "Activity")
    }

    @MainActor
    func testS2_savingUpdatesTripTotal() throws {
        let (app, trip) = launchWithTrip("Trip S2")
        openExpense(app)
        replaceAmount(app, with: "55")
        waitUntilSavable(app).tap()

        assertBackInTrip(app, trip)
        XCTAssertTrue(expenseRow(app, amount: "55.00").waitForExistence(timeout: 10), "the row kept the old amount")
        XCTAssertTrue(total(app, "55.00").waitForExistence(timeout: 10), "the trip total kept the old amount")
        shoot(app, "S2")
        let detail = isPad ? "IPadTripDetail" : "TravelDetail"
        try auditAccessibility(app, "S2", screens: "TravelDetail", detail, "Home", "Settings", "Activity")
    }

    @MainActor
    func testS3_cancelChangesNothing() throws {
        let (app, trip) = launchWithTrip("Trip S3")
        openExpense(app)
        // With an edit pending, so Cancel has something to throw away.
        replaceAmount(app, with: "55")
        waitUntilSavable(app)
        app.navigationBars["Edit Transaction"].buttons["Cancel"].tap()

        assertBackInTrip(app, trip)
        XCTAssertTrue(expenseRow(app, amount: "40.00").exists, "the row changed")
        XCTAssertTrue(total(app, "40.00").exists, "the trip total changed")
        shoot(app, "S3")
    }

    @MainActor
    func testS4_activityTripRow() throws {
        let (app, trip) = launchWithTrip("Trip S4")
        hittable(app.navigationBars[trip].buttons.matching(label("Done"))).tap()
        hittable(app.navigationBars["Travels"].buttons.matching(label("Close"))).tap()

        if isPad {
            // No trip rows in the iPad ledger: the check is that a ledger row still opens its editor.
            app.collectionViews["Sidebar"].staticTexts["Activity"].firstMatch.tap()
            let row = app.staticTexts["Hotel"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "no Hotel row in the ledger")
            row.tap()
            let update = app.buttons.matching(label("Update Transaction")).firstMatch
            XCTAssertTrue(update.waitForExistence(timeout: 10), "the ledger row opened no editor")
            let name = app.textFields.matching(NSPredicate(format: "value == 'Hotel'")).firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5), "the editor is not the Hotel expense's")
            shoot(app, "S4")
        } else {
            // At the largest text size an older iOS builds the row only once it is scrolled near.
            scrollTo(app.buttons.matching(label(containing: trip)).firstMatch, in: app)
            openTrip(app, trip)
            openExpense(app)
            shoot(app, "S4")
            app.navigationBars["Edit Transaction"].buttons["Cancel"].tap()
            assertBackInTrip(app, trip)
        }
    }

    @MainActor
    func testS5_deleteRemovesFromTrip() throws {
        let (app, trip) = launchWithTrip("Trip S5")
        openExpense(app)
        app.navigationBars["Edit Transaction"].buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["This action cannot be undone."].waitForExistence(timeout: 5), "no delete confirmation")
        // The dialog's button comes after the toolbar's own "Delete" in the tree.
        let confirm = app.buttons.matching(label("Delete")).allElementsBoundByIndex.last { $0.isHittable }
        try XCTUnwrap(confirm, "no Delete button in the confirmation").tap()

        assertBackInTrip(app, trip)
        XCTAssertTrue(app.staticTexts["No expenses yet"].waitForExistence(timeout: 10), "the deleted expense is still in the trip")
        XCTAssertTrue(total(app, "€0.00").waitForExistence(timeout: 10), "the trip total kept the deleted amount")
        shoot(app, "S5")

        // Deleted, not just unlinked from the trip: Activity's search finds nothing.
        hittable(app.navigationBars[trip].buttons.matching(label("Done"))).tap()
        hittable(app.navigationBars["Travels"].buttons.matching(label("Close"))).tap()
        if isPad { app.collectionViews["Sidebar"].staticTexts["Activity"].firstMatch.tap() }
        let search = app.searchFields.firstMatch
        // iPhone keeps the field above the list until it is pulled down.
        if !search.waitForExistence(timeout: 3) { app.swipeDown() }
        focus(search)
        search.typeText("Hotel")
        let nothing = app.descendants(matching: .any).matching(label(containing: "No Results")).firstMatch
        XCTAssertTrue(nothing.waitForExistence(timeout: 10), "the expense is still in Activity")
    }

    // MARK: - Steps

    /// A trip holding one €40 "Hotel" expense, built through the UI, with its detail open.
    /// The name is unique per attempt: trips survive the relaunch of a retried test.
    @MainActor
    private func launchWithTrip(_ base: String) -> (XCUIApplication, String) {
        let trip = "\(base) \(Int.random(in: 1000...9999))"
        let app = launchApp(isPad ? ["-whatsNewTravelsFixture"] : [])
        openTravels(app)

        hittable(app.navigationBars["Travels"].buttons.matching(label("Add Travel"))).tap()
        let name = app.textFields["Travel name"]
        focus(name)
        name.typeText(trip)
        app.navigationBars["New Travel"].buttons["Add Travel"].tap()

        openTrip(app, trip)
        hittable(app.buttons.matching(label("Add expense"))).tap()
        addHotelExpense(app)

        openTravels(app)
        openTrip(app, trip)
        XCTAssertTrue(expenseRow(app, amount: "40.00").waitForExistence(timeout: 10), "seeding: the expense is not in the trip")
        return (app, trip)
    }

    @MainActor
    private func openTravels(_ app: XCUIApplication) {
        if isPad {
            let settings = app.collectionViews["Sidebar"].staticTexts["Settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 30), "no Settings entry in the sidebar")
            settings.tap()
            XCTAssertTrue(app.segmentedControls.buttons["Auto"].waitForExistence(timeout: 10), "Settings never opened")
            let whatsNew = app.buttons.matching(label(beginningWith: "What's New")).firstMatch
            scrollTo(whatsNew, in: app)
            whatsNew.tap()
            let open = app.buttons.matching(label("Open Travels")).firstMatch
            scrollTo(open, in: app)
            open.tap()
        } else {
            let tab = app.tabBars.buttons["Activity"]
            XCTAssertTrue(tab.waitForExistence(timeout: 30), "tab bar never appeared")
            tab.tap()
            hittable(app.buttons.matching(label("Travels"))).tap()
        }
        XCTAssertTrue(app.navigationBars["Travels"].waitForExistence(timeout: 10), "Travels never opened")
    }

    @MainActor
    private func openTrip(_ app: XCUIApplication, _ trip: String) {
        hittable(app.buttons.matching(label(containing: trip))).tap()
        XCTAssertTrue(app.navigationBars[trip].waitForExistence(timeout: 10), "the trip did not open")
    }

    @MainActor
    private func addHotelExpense(_ app: XCUIApplication) {
        // iPad shows the form in the inspector, with no "New Transaction" bar: look for its controls.
        let amount = amountField(app)
        XCTAssertTrue(amount.waitForExistence(timeout: 10), "no add form")
        focus(amount)
        amount.typeText("40")
        // On iPhone the keyboard covers the fields below; its "Done" closes it.
        hittable(app.buttons.matching(label("Done"))).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed up")
        // "More" opens the full list instead of picking a category.
        hittable(app.scrollViews["categoryStrip"].buttons
            .matching(NSPredicate(format: "NOT label CONTAINS 'More'"))).tap()
        let note = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Name (optional)'")).firstMatch
        focus(note)
        note.typeText("Hotel")
        let add = app.buttons.matching(label("Add Transaction")).firstMatch
        add.tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 10), "the add form stayed open")
    }

    @MainActor
    private func openExpense(_ app: XCUIApplication) {
        hittable(app.buttons.matching(label(containing: "Hotel"))).tap()
        XCTAssertTrue(app.navigationBars["Edit Transaction"].waitForExistence(timeout: 10), "tapping the expense opened no editor")
    }

    /// The confirm button, once the form has registered a change.
    @MainActor
    @discardableResult
    private func waitUntilSavable(_ app: XCUIApplication) -> XCUIElement {
        let save = app.navigationBars["Edit Transaction"].buttons["Update Transaction"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: save)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 5), .completed, "nothing to save")
        return save
    }

    @MainActor
    private func replaceAmount(_ app: XCUIApplication, with value: String) {
        let amount = amountField(app)
        // The right edge puts the cursor after the last digit.
        focus(amount, at: CGVector(dx: 0.97, dy: 0.5))
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + value)
    }

    /// Taps until the field has the keyboard: a tap made while the sheet still moves is lost.
    @MainActor
    private func focus(_ field: XCUIElement, at point: CGVector? = nil) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no field \(field)")
        for _ in 0..<3 {
            // An element tap scrolls the field into view first; a coordinate tap does not.
            if let point { field.coordinate(withNormalizedOffset: point).tap() } else { field.tap() }
            let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
            if XCTWaiter().wait(for: [focused], timeout: 3) == .completed { return }
        }
        XCTFail("\(field) never got the keyboard")
    }

    /// Short drags down the middle of the screen (the detail column on iPad) until it can be tapped.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<15 {
            if element.waitForExistence(timeout: 1) && element.isHittable { return }
            scrollUp(app)
        }
        XCTFail("\(element) never scrolled into view")
    }

    @MainActor
    private func assertBackInTrip(_ app: XCUIApplication, _ trip: String) {
        XCTAssertTrue(app.navigationBars["Edit Transaction"].waitForNonExistence(timeout: 10), "the editor stayed open")
        XCTAssertTrue(app.navigationBars[trip].waitForExistence(timeout: 5), "the trip closed")
    }

    // MARK: - Queries

    @MainActor
    private func amountField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch
    }

    @MainActor
    private func expenseRow(_ app: XCUIApplication, amount: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Hotel' AND label CONTAINS %@", amount)).firstMatch
    }

    /// The trip's total card, read as one element ("Total, -€40.00, 1 expense").
    @MainActor
    private func total(_ app: XCUIApplication, _ amount: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Total' AND label CONTAINS %@", amount))
            .firstMatch
    }

    /// The match on top: with sheets stacked, the screens underneath are still in the tree.
    @MainActor
    private func hittable(_ query: XCUIElementQuery) -> XCUIElement {
        XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 10), "nothing matches \(query)")
        return query.allElementsBoundByIndex.first { $0.isHittable } ?? query.firstMatch
    }

    private func label(_ exact: String) -> NSPredicate {
        NSPredicate(format: "label == %@", exact)
    }

    private func label(beginningWith prefix: String) -> NSPredicate {
        NSPredicate(format: "label BEGINSWITH %@", prefix)
    }

    private func label(containing part: String) -> NSPredicate {
        NSPredicate(format: "label CONTAINS %@", part)
    }
}
