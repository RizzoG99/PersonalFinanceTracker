//
//  LockKeyboardScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #521: while the PIN screen is up, no field behind it may hold the keyboard. These wait out the
//  real 30 s grace period (`BiometricAuthService.defaultGraceInterval`) instead of shortening it.
//

import XCTest

final class LockKeyboardScenarioTests: ScenarioTestCase {

    /// S1 and S2 of the issue: one lock cycle shows both.
    @MainActor
    func testS1_pinScreenHasNoKeyboardAndFormSurvives() throws {
        try skipInDark()
        let app = launchApp()
        openAddFocused(app)
        amountField(app).typeText("12")
        XCTAssertEqual(amountField(app).value as? String, "12")
        lock(app)
        assertLockedWithoutKeyboard(app, "S1")
        for digit in 0...9 {
            XCTAssertTrue(app.buttons["\(digit)"].firstMatch.isHittable, "PIN key \(digit) can't be tapped")
        }
        unlock(app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "focus did not come back after unlocking")
        XCTAssertEqual(amountField(app).value as? String, "12", "the amount changed while locked")
        shoot(app, "S2")
    }

    @MainActor
    func testS3_focusReturnsWithinGrace() throws {
        try skipInDark()
        let app = launchApp()
        openAddFocused(app)
        amountField(app).typeText("12")
        leave(app)
        app.activate()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "keyboard did not come back")
        XCTAssertFalse(app.staticTexts["Enter your PIN"].exists, "locked within the grace period")
        XCTAssertEqual(amountField(app).value as? String, "12")
        shoot(app, "S3")
    }

    /// A widget opens the form, which focuses Amount by itself, while the app is locked.
    @MainActor
    func testS4_formOpenedWhileLockedWaitsForThePIN() throws {
        try skipInDark()
        if UIDevice.current.userInterfaceIdiom == .pad { throw XCTSkip("only the iPhone shell opens the form from a widget") }
        let app = launchApp()
        // The first-ever open skips auto-focus (`isFirstEverOpen`), so use it up.
        openAddFocused(app)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "keyboard stayed after Cancel")
        leaveUntilGraceExpires(app)
        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "personalfinancetraker://add-transaction")))
        assertLockedWithoutKeyboard(app, "S4")
        unlock(app)
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 5), "the widget's form did not open")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Amount did not take focus after unlocking")
        shoot(app, "S4-unlocked")
    }

    /// The other screens with a text field.
    @MainActor
    func testS5_searchAndWhatIf() throws {
        try skipInDark()
        var app = launchApp()
        open(app, "Activity", tab: "Activity")
        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 5) { app.swipeDown() }
        assertNoKeyboardOnceLocked(app, search, "S5-search")

        app = launchApp()
        let whatIf = app.buttons["What if I spend…"]
        XCTAssertTrue(whatIf.waitForExistence(timeout: 30), "no What if row on Home")
        whatIf.tap()
        assertNoKeyboardOnceLocked(app, app.textFields["whatIfAmount"], "S5-whatif")
    }

    @MainActor
    func testS6_budgetsGoalAndSettings() throws {
        try skipInDark()
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        var app = launchApp()
        open(app, "Budgets", tab: "Plan")
        if !isPad { reveal(app.buttons["Manage"].firstMatch, app).tap() }
        let budget = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'budget-'")).firstMatch
        assertNoKeyboardOnceLocked(app, budget, "S6-budgets")

        app = launchApp()
        open(app, "Goals", tab: "Plan")
        reveal(app.buttons.matching(NSPredicate(format: "label ==[c] 'Add Goal'")).firstMatch, app).tap()
        assertNoKeyboardOnceLocked(app, app.textFields["Goal name"], "S6-goal")

        app = launchApp()
        if isPad {
            open(app, "Settings", tab: "")
        } else {
            let profile = app.buttons["Open profile"]
            XCTAssertTrue(profile.waitForExistence(timeout: 30), "no Settings button")
            profile.tap()
        }
        assertNoKeyboardOnceLocked(app, app.textFields["Name"], "S6-settings")
    }

    // MARK: - Steps

    @MainActor
    private func assertNoKeyboardOnceLocked(_ app: XCUIApplication, _ field: XCUIElement, _ scenario: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "\(scenario): no field")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "\(scenario): keyboard did not appear")
        lock(app)
        assertLockedWithoutKeyboard(app, scenario)
    }

    @MainActor
    private func leave(_ app: XCUIApplication) {
        // Not the Home button: on iPhone Duo's simulator pressing it left the app in front.
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
        let away = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in MainActor.assumeIsolated { app.state != .runningForeground } }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [away], timeout: 10), .completed, "the app never left the foreground")
    }

    @MainActor
    private func leaveUntilGraceExpires(_ app: XCUIApplication) {
        leave(app)
        Thread.sleep(forTimeInterval: 32)
    }

    @MainActor
    private func lock(_ app: XCUIApplication) {
        leaveUntilGraceExpires(app)
        app.activate()
    }

    @MainActor
    private func assertLockedWithoutKeyboard(_ app: XCUIApplication, _ scenario: String) {
        XCTAssertTrue(app.staticTexts["Enter your PIN"].waitForExistence(timeout: 10), "\(scenario): no PIN screen")
        // Focus is handed back after the scene is active, so give a late keyboard time to show.
        let cameBack = app.keyboards.firstMatch.waitForExistence(timeout: 3)
        shoot(app, scenario)
        XCTAssertFalse(cameBack, "\(scenario): the keyboard is up over the PIN screen")
        let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true"))
        XCTAssertEqual(focused.count, 0, "\(scenario): a field behind the PIN screen has focus")
    }

    /// The PIN `-skipOnboarding` sets.
    @MainActor
    private func unlock(_ app: XCUIApplication) {
        for digit in ["1", "2", "3", "4"] { app.buttons[digit].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Enter your PIN"].waitForNonExistence(timeout: 5), "PIN did not unlock")
    }

    @MainActor
    private func openAddFocused(_ app: XCUIApplication) {
        let add = app.buttons["Add transaction"].firstMatch
        // 60 s: a pass's first launch after a simulator cold boot can stall (#341).
        XCTAssertTrue(add.waitForExistence(timeout: 60), "no Add transaction button")
        add.tap()
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "no amount field")
        // A clean install's first iPhone open skips auto-focus (`isFirstEverOpen`).
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { amountField(app).tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "keyboard did not appear for Amount")
    }

    /// CurrencyAmountField's placeholder.
    @MainActor
    private func amountField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch
    }

    /// iPhone reaches it through a tab, iPad through its own sidebar row.
    @MainActor
    private func open(_ app: XCUIApplication, _ sidebarRow: String, tab: String) {
        if UIDevice.current.userInterfaceIdiom == .pad {
            app.collectionViews["Sidebar"].staticTexts[sidebarRow].firstMatch.tap()
        } else {
            // iPhone Duo draws the tabs as a side rail, which isn't a tab bar to XCUITest.
            let inBar = app.tabBars.buttons[tab]
            let button = inBar.waitForExistence(timeout: 10) ? inBar : app.buttons[tab].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 30), "no \(tab) tab")
            button.tap()
        }
    }

    @MainActor
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) -> XCUIElement {
        _ = element.waitForExistence(timeout: 5)
        scrollUntil(atMost: 25, drag: { scrollUp(app.scrollViews.firstMatch) }) { element.exists && element.isHittable }
        return element
    }
}
