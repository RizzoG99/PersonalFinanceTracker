//
//  ScenarioTravelSteps.swift
//  PersonalFinanceTrakerUITests
//
//  Steps shared by the trip scenarios (#469, #478). A base class rather than an extension of
//  ScenarioTestCase: other scenario classes have private helpers with some of these names.
//

import XCTest

class TravelScenarioSteps: ScenarioTestCase {

    /// Activity, from the iPad sidebar or the iPhone tab bar.
    @MainActor
    func openActivity(_ app: XCUIApplication) {
        let entry = UIDevice.current.userInterfaceIdiom == .pad
            ? app.collectionViews["Sidebar"].staticTexts["Activity"].firstMatch
            : app.tabBars.buttons["Activity"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30), "no Activity entry")
        entry.tap()
    }

    /// Travels through Activity's own button (#478).
    @MainActor
    func openTravels(_ app: XCUIApplication) {
        openActivity(app)
        hittable(app.buttons.matching(label("Travels"))).tap()
        XCTAssertTrue(app.navigationBars["Travels"].waitForExistence(timeout: 10), "Travels never opened")
    }

    /// Trips survive until the pass's next reinstall, so a test clears them to start from none:
    /// the empty state is reachable and the screenshots don't depend on what ran before.
    @MainActor
    func deleteAllTravels(_ app: XCUIApplication) {
        let rows = app.buttons.matching(identifier: "travelRow")
        for _ in 0..<30 {
            let row = rows.firstMatch
            guard row.waitForExistence(timeout: 2) else { break }
            let name = row.label
            row.swipeLeft()
            hittable(app.buttons.matching(label("Delete"))).tap()
            hittable(app.buttons.matching(label("Delete Travel"))).tap()
            _ = rows.matching(label(name)).firstMatch.waitForNonExistence(timeout: 5)
        }
        XCTAssertTrue(app.staticTexts["No travels yet"].waitForExistence(timeout: 10), "trips left over")
    }

    /// From the open Travels list.
    @MainActor
    func addTravel(_ app: XCUIApplication, _ trip: String) {
        hittable(app.navigationBars["Travels"].buttons.matching(label("Add Travel"))).tap()
        let name = app.textFields["Travel name"]
        focus(name)
        name.typeText(trip)
        app.navigationBars["New Travel"].buttons["Add Travel"].tap()
        XCTAssertTrue(app.navigationBars["New Travel"].waitForNonExistence(timeout: 10), "the travel form stayed open")
    }

    @MainActor
    func openTrip(_ app: XCUIApplication, _ trip: String) {
        hittable(app.buttons.matching(label(containing: trip))).tap()
        XCTAssertTrue(app.navigationBars[trip].waitForExistence(timeout: 10), "the trip did not open")
    }

    /// A "Hotel" expense, €40 unless told otherwise, in an add form that is already on screen.
    @MainActor
    func addHotelExpense(_ app: XCUIApplication, amount value: String = "40") {
        // iPad shows the form in the inspector, with no "New Transaction" bar: look for its controls.
        let amount = amountField(app)
        XCTAssertTrue(amount.waitForExistence(timeout: 10), "no add form")
        focus(amount)
        amount.typeText(value)
        // On iPhone the keyboard covers the fields below; its "Done" closes it.
        hittable(app.buttons.matching(label("Done"))).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed up")
        // "More" opens the full list instead of picking a category.
        hittable(categoryStrip(app).buttons
            .matching(NSPredicate(format: "NOT label CONTAINS 'More'"))).tap()
        let note = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Name (optional)'")).firstMatch
        // At accessibility sizes the categories are a column of rows, so Name starts far below.
        scrollUntil(atMost: 12, drag: { dragFormUp(app) }) { note.exists }
        focus(note)
        note.typeText("Hotel")
        let add = app.buttons.matching(label("Add Transaction")).firstMatch
        add.tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 10), "the add form stayed open")
    }

    @MainActor
    func amountField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch
    }

    /// Taps until the field has the keyboard: a tap made while the sheet still moves is lost.
    @MainActor
    func focus(_ field: XCUIElement, at point: CGVector? = nil) {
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
    func scrollTo(_ element: XCUIElement, in scrollView: XCUIElement) {
        _ = element.waitForExistence(timeout: 2)
        XCTAssertTrue(scrollUntil(atMost: 15, drag: { scrollUp(scrollView) }) { element.exists && element.isHittable },
                      "\(element) never scrolled into view")
    }

    /// The match on top: with sheets stacked, the screens underneath are still in the tree.
    @MainActor
    func hittable(_ query: XCUIElementQuery) -> XCUIElement {
        XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 10), "nothing matches \(query)")
        return query.allElementsBoundByIndex.first { $0.isHittable } ?? query.firstMatch
    }

    func label(_ exact: String) -> NSPredicate {
        NSPredicate(format: "label == %@", exact)
    }

    func label(beginningWith prefix: String) -> NSPredicate {
        NSPredicate(format: "label BEGINSWITH %@", prefix)
    }

    func label(containing part: String) -> NSPredicate {
        NSPredicate(format: "label CONTAINS %@", part)
    }
}
