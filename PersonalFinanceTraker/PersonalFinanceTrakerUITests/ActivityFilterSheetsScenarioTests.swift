//
//  ActivityFilterSheetsScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #102: the custom date range opens as a small sheet. #101: the amount filter uses the app's
//  shared keyboard bar.
//

import XCTest

final class ActivityFilterSheetsScenarioTests: TravelScenarioSteps {

    @MainActor
    func testS1_customRangeIsACompactSheet() throws {
        let app = openActivityChips()
        tap(chip(app, "Date"), app)
        app.buttons["Custom…"].tap()
        let bar = app.navigationBars["Custom Range"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "no Custom Range sheet")
        shoot(app, "S1")
        // iPad presents it as a centred form sheet, so the position says nothing there. At
        // accessibility text sizes it is meant to be tall.
        if UIDevice.current.userInterfaceIdiom == .phone, !isLargeText {
            XCTAssertGreaterThan(bar.frame.minY, app.windows.firstMatch.frame.height / 2, "the sheet is still full height")
        }
        XCTAssertTrue(app.buttons["Apply"].isHittable, "Apply not reachable")
        try auditAccessibility(app, "S1", screens: "CustomRange", "Activity", "IPadLedger")
    }

    @MainActor
    func testS2_amountFilterUsesTheSharedKeyboardBar() throws {
        let app = openActivityChips()
        tap(chip(app, "Amount"), app)
        let fields = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Any'"))
        let minimum = fields.element(boundBy: 0)
        XCTAssertTrue(minimum.waitForExistence(timeout: 5), "no Min field")
        minimum.tap()
        let done = app.buttons["keyboardDone"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "no shared Done above the keyboard")
        app.buttons["Next field"].tap()
        XCTAssertTrue(waitForFocus(fields.element(boundBy: 1)), "Next did not focus Max")
        app.buttons["Previous field"].tap()
        XCTAssertTrue(waitForFocus(minimum), "Previous did not focus Min")
        shoot(app, "S2")
        if !isLargeText {
            let header = app.staticTexts["Amount range"]
            XCTAssertGreaterThanOrEqual(header.frame.minY, app.navigationBars["Amount"].frame.maxY, "the header is under the bar")
        }
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Done left the keyboard up")
        try auditAccessibility(app, "S2", screens: "AmountFilter", "Activity", "IPadLedger")
    }

    // MARK: - Steps

    private var isLargeText: Bool {
        ProcessInfo.processInfo.environment["SCENARIO_VARIANT"]?.contains("axxxl") == true
    }

    @MainActor
    private func openActivityChips() -> XCUIApplication {
        let app = launchApp(isLargeText ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        openActivity(app)
        XCTAssertTrue(chip(app, "Type").waitForExistence(timeout: 10), "no filter chips")
        return app
    }

    /// The iPad ledger's column headers share the chips' names; the chips come first on screen.
    @MainActor
    private func chip(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// At large text sizes the chip strip runs off screen: swipe it along the first chip's row.
    @MainActor
    private func tap(_ target: XCUIElement, _ app: XCUIApplication) {
        let row = chip(app, "Type").frame.midY
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let width = app.windows.firstMatch.frame.width
        for _ in 0..<5 where !target.isHittable {
            origin.withOffset(CGVector(dx: width * 0.9, dy: row))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: width * 0.5, dy: row)),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        target.tap()
    }

    private func waitForFocus(_ element: XCUIElement) -> Bool {
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: element)
        return XCTWaiter().wait(for: [focused], timeout: 5) == .completed
    }
}
