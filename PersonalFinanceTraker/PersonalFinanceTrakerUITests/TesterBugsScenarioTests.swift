//
//  TesterBugsScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #470: "+" straight after saving opens a blank form. #487: Insights' jump to Breakdown.
//

import XCTest

final class TesterBugsScenarioTests: ScenarioTestCase {

    @MainActor
    func testS1_addAfterSaveIsBlank() throws {
        let app = launchApp()
        saveExpense(app)
        XCTAssertTrue(amountField(app).waitForNonExistence(timeout: 10), "the form did not close")
        app.buttons["Add transaction"].firstMatch.tap()
        assertBlank(app, "S1")
    }

    /// The tap lands while the saved form is still closing.
    @MainActor
    func testS2_addWhileClosingIsBlank() throws {
        let app = launchApp()
        let add = app.buttons["Add transaction"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add transaction button")
        let spot = add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        saveExpense(app)
        for _ in 0..<3 { spot.tap() }
        if !amountField(app).waitForExistence(timeout: 3) { spot.tap() }
        assertBlank(app, "S2")
    }

    /// #487: the jump ends with Breakdown right under the navigation bar, and the next drag
    /// follows the finger. The failure was intermittent, so it runs three times.
    @MainActor
    func testS3_jumpToBreakdown() throws {
        for attempt in 1...3 {
            let app = launchApp(["-seedMonthlyRecap", "full"])
            if UIDevice.current.userInterfaceIdiom == .pad {
                // The first "Insights" in the sidebar is the section header.
                app.collectionViews["Sidebar"].staticTexts.matching(identifier: "Insights").element(boundBy: 1).tap()
            } else {
                app.tabBars.buttons["Insights"].tap()
            }
            let jump = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'See ' AND label ENDSWITH 'in detail'")).firstMatch
            XCTAssertTrue(jump.waitForExistence(timeout: 10), "no monthly recap")
            jump.tap()
            // The notification permission is asked on the first tap.
            let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
            if alert.waitForExistence(timeout: 3) { alert.buttons.element(boundBy: 1).tap() }
            Thread.sleep(forTimeInterval: 2)
            shoot(app, "S3-after-\(attempt)")

            let header = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Breakdown'")).firstMatch
            let landed = header.frame.minY
            // On iPhone the large title collapses, and maxY can keep reporting its height; on iPad
            // the title stays large.
            let bar = app.navigationBars["Insights"].frame
            let barBottom = UIDevice.current.userInterfaceIdiom == .pad ? bar.maxY : bar.minY + 54
            XCTAssertEqual(landed, barBottom, accuracy: 20, "attempt \(attempt): Breakdown is not under the bar")

            // A short, slow drag: the snap-back in the recording followed one.
            let from = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -90)), withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 2)
            XCTAssertLessThan(header.frame.minY, landed - 40, "attempt \(attempt): the drag snapped back")

            // Back at the top the bar still has its title.
            app.scrollViews.firstMatch.swipeDown(velocity: .fast)
            app.scrollViews.firstMatch.swipeDown(velocity: .fast)
            Thread.sleep(forTimeInterval: 2)
            shoot(app, "S3-top-\(attempt)")
            XCTAssertGreaterThan(header.frame.minY, landed + 200, "attempt \(attempt): snapped back down on the way up")
        }
    }

    // MARK: - Steps

    @MainActor
    private func saveExpense(_ app: XCUIApplication) {
        let add = app.buttons["Add transaction"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add transaction button")
        add.tap()
        let amount = amountField(app)
        XCTAssertTrue(amount.waitForExistence(timeout: 10), "no add form")
        amount.tap()
        amount.typeText("40")
        // At the largest text size the keyboard covers the categories. By identifier: the label
        // "Done" also matches the system keyboard's return key.
        app.buttons["keyboardDone"].firstMatch.tap()
        categoryStrip(app).buttons.firstMatch.tap()
        app.buttons["Add Transaction"].firstMatch.tap()
    }

    @MainActor
    private func assertBlank(_ app: XCUIApplication, _ scenario: String) {
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "no add form")
        shoot(app, scenario)
        XCTAssertTrue(["", "0"].contains(amountField(app).value as? String ?? "?"), "amount: \(amountField(app).value ?? "nil")")
    }

    /// CurrencyAmountField: placeholder "0", no accessibility label of its own.
    @MainActor
    private func amountField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch
    }
}
