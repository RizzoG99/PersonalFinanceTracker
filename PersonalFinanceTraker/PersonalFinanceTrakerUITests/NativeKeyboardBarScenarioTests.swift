//
//  NativeKeyboardBarScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #468 and #229: the keyboard buttons are the native iOS ones, chevrons leading and Done
//  trailing, and their space reserve belongs to the scroll view, not to the Safe to Spend card.
//

import XCTest

final class NativeKeyboardBarScenarioTests: ScenarioTestCase {

    /// #468: focusing the what-if field used to add a blank band inside the card.
    @MainActor
    func testS1_focusKeepsCardHeight() throws {
        try skipInDark()
        let app = openWhatIf()
        let gap = gapBelowField(app)
        focusWhatIf(app)
        XCTAssertEqual(gapBelowField(app), gap, accuracy: 1, "the card grew when the field took focus")
        shoot(app, "S1")
    }

    @MainActor
    func testS2_resultVisibleAboveBar() throws {
        let app = openWhatIf()
        focusWhatIf(app)
        app.textFields["whatIfAmount"].typeText("12")
        XCTAssertTrue(result(app).waitForExistence(timeout: 5), "no what-if result")
        // At the default size both show with no scrolling; at large sizes scrolling reaches them.
        assertVisible(app.textFields["whatIfAmount"], app, mayScroll: isLargeText)
        assertVisible(result(app), app, mayScroll: isLargeText)
        shoot(app, "S2")
        done(app).tap()
        // A tap that lands while the reveal scroll still coasts only stops it: tap again once.
        if !app.keyboards.firstMatch.waitForNonExistence(timeout: 2) { done(app).tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Done left the keyboard up")
        try auditAccessibility(app, "S2", screens: "Home")
    }

    @MainActor
    func testS3_doneLeavesNoSpace() throws {
        try skipInDark()
        let app = openWhatIf()
        let gap = gapBelowField(app)
        focusWhatIf(app)
        done(app).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Done left the keyboard up")
        XCTAssertTrue(done(app).waitForNonExistence(timeout: 5), "Done button stayed")
        // The space reserve follows the focus, so a field that kept it would keep the space too.
        let unfocused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == false"), object: app.textFields["whatIfAmount"])
        XCTAssertEqual(XCTWaiter().wait(for: [unfocused], timeout: 5), .completed, "the field kept focus")
        XCTAssertEqual(gapBelowField(app), gap, accuracy: 1, "space left behind in the card")
        shoot(app, "S3")
    }

    @MainActor
    func testS4_loneDoneSitsTrailing() throws {
        try skipInDark()
        let app = openWhatIf()
        focusWhatIf(app)
        XCTAssertEqual(app.buttons.matching(identifier: "keyboardDone").count, 1, "expected one Done")
        assertTrailing(done(app), app)
        shoot(app, "S4")
    }

    @MainActor
    func testS5_addTransactionBar() throws {
        let app = launch()
        openAddFocused(app)
        let previous = app.buttons["Previous field"]
        assertLeading(previous, then: app.buttons["Next field"], app)
        assertTrailing(done(app), app)
        XCTAssertEqual(app.buttons.matching(identifier: "keyboardDone").count, 1, "another screen's Done is in the bar")
        shoot(app, "S5")
        app.buttons["Next field"].tap()
        XCTAssertTrue(waitForFocus(app.textFields["Name (optional)"]), "Name did not take focus")
        previous.tap()
        XCTAssertTrue(waitForFocus(amountField(app)), "Amount did not take focus back")

        for name in ["Keep adding", "Repeat", "Math operation"] {
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5) && app.buttons[name].isHittable, "\(name) not hittable")
        }
        shoot(app, "S5-extras")
        openCalculator(app)
        shoot(app, "S5-math")
        // #272's unattributed finding was only seen on iPhone: iPad doesn't get its exception.
        if UIDevice.current.userInterfaceIdiom == .phone {
            try auditAccessibility(app, "S5", screens: "AddTransaction", "Home", "KeyboardUp")
        } else {
            try auditAccessibility(app, "S5", screens: "AddTransaction", "Home")
        }
    }

    /// Each part launches on its own, so none depends on where the previous one left the screen.
    @MainActor
    func testS6_lowFieldsStayAboveBar() throws {
        try skipInDark()
        var app = launch()
        openAddFocused(app)
        let name = app.textFields["Name (optional)"]
        // At accessibility sizes the categories are a column of rows, so Name starts far below.
        scrollUntil(atMost: 12, drag: { dragFormUp(app) }) { name.exists }
        name.tap()
        XCTAssertTrue(waitForFocus(name), "Name did not take focus")
        assertVisible(name, app)
        shoot(app, "S6-add")

        // Goal sheet: the target amount is its lowest field.
        app = launch()
        open(app, "Goals", tab: "Plan")
        let addGoal = app.buttons.matching(NSPredicate(format: "label ==[c] 'Add Goal'")).firstMatch
        reveal(addGoal, in: app.scrollViews.firstMatch)
        addGoal.tap()
        let goalName = app.textFields["Goal name"]
        XCTAssertTrue(goalName.waitForExistence(timeout: 10), "no goal form")
        goalName.tap()
        app.buttons["Next field"].tap()
        let target = app.textFields["goalTargetAmount"]
        XCTAssertTrue(waitForFocus(target), "target amount did not take focus")
        assertVisible(target, app)
        shoot(app, "S6-goal")

        // Budgets: the last category row, just above the total.
        app = launch()
        open(app, "Budgets", tab: "Plan")
        if UIDevice.current.userInterfaceIdiom != .pad {
            let manage = app.buttons["Manage"].firstMatch
            reveal(manage, in: app.scrollViews.firstMatch)
            manage.tap()
        }
        XCTAssertTrue(app.navigationBars["Budgets"].waitForExistence(timeout: 10), "no Budgets screen")
        let list = app.collectionViews.matching(NSPredicate(format: "identifier != 'Sidebar' AND label != 'Sidebar'")).firstMatch
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] 'Total budgeted'")).firstMatch
        reveal(total, in: list)
        let footer = total.frame.minY
        let rows = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'budget-'"))
            .allElementsBoundByIndex.filter { $0.isHittable && $0.frame.maxY <= footer }
        let last = try XCTUnwrap(rows.max { $0.frame.maxY < $1.frame.maxY }, "no budget rows")
        let row = app.textFields[last.identifier]
        row.tap()
        XCTAssertTrue(waitForFocus(row), "budget row did not take focus")
        assertVisible(row, app)
        shoot(app, "S6-budgets")
    }

    @MainActor
    func testS7_landscapeNothingClipped() throws {
        try skipInDark()
        if UIDevice.current.userInterfaceIdiom == .pad { throw XCTSkip("iPhone landscape only") }
        var app = launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        openAddFocused(app)
        for button in [app.buttons["Previous field"], app.buttons["Next field"], done(app)]
            + ["Keep adding", "Repeat", "Math operation"].map({ app.buttons[$0].firstMatch }) {
            XCTAssertTrue(button.isHittable, "\(button.label) not hittable in landscape")
        }
        assertVisible(amountField(app), app, minY: 0)
        shoot(app, "S7-add")
        openCalculator(app)
        shoot(app, "S7-math")

        app = launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        expandWhatIf(app)
        focusWhatIf(app)
        app.textFields["whatIfAmount"].typeText("12")
        XCTAssertTrue(result(app).waitForExistence(timeout: 5), "no what-if result")
        // Both may not fit at once in landscape: each is checked, and shot, where it is whole.
        assertVisible(app.textFields["whatIfAmount"], app, minY: 0, mayScroll: true)
        shoot(app, "S7-whatif-field")
        assertVisible(result(app), app, minY: 0, mayScroll: true)
        shoot(app, "S7-whatif")
    }

    /// #492: the three groups (‹ ›, the extras, Done) are evenly spaced, and at the largest text the
    /// extras are still icons in the bar, with Done in it too.
    @MainActor
    func testS8_barGroupsEvenlySpaced() throws {
        try skipInDark()
        let app = launch()
        openAddFocused(app)
        let extras = ["Keep adding", "Repeat", "Math operation"].map { app.buttons[$0].firstMatch }
        for button in extras {
            XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable, "\(button.label) not in the bar")
        }
        XCTAssertFalse(app.buttons["More options"].exists, "the extras are folded into a menu")
        XCTAssertTrue(done(app).isHittable, "Done is not in the bar")
        let first = extras.map(\.frame.minX).min() ?? 0
        let last = extras.map(\.frame.maxX).max() ?? 0
        let before = first - app.buttons["Next field"].frame.maxX
        let after = done(app).frame.minX - last
        // iPhone only: iPad keeps ‹ › leading and Done trailing, with the extras between.
        if UIDevice.current.userInterfaceIdiom != .pad {
            XCTAssertEqual(before, after, accuracy: 3, "gaps around the extras: \(before) and \(after)")
        }
        shoot(app, "S8")
        // On Name there are no extras: ‹ › and Done only, with no empty group between them.
        app.buttons["Next field"].tap()
        XCTAssertTrue(waitForFocus(app.textFields["Name (optional)"]), "Name did not take focus")
        XCTAssertTrue(done(app).isHittable, "Done is not in the bar on Name")
        shoot(app, "S8-name")
    }

    // MARK: - Steps

    /// The content size also goes in as a launch argument on the large-text passes: that is how
    /// the audit knows to apply its AX-only known issues (as `DynamicTypeScenarioTests` does).
    @MainActor
    private func launch() -> XCUIApplication {
        launchApp(isLargeText
            ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            : [])
    }

    private var isLargeText: Bool {
        ProcessInfo.processInfo.environment["SCENARIO_VARIANT"]?.contains("axxxl") == true
    }

    @MainActor
    private func openWhatIf() -> XCUIApplication {
        let app = launch()
        expandWhatIf(app)
        return app
    }

    @MainActor
    private func expandWhatIf(_ app: XCUIApplication) {
        let home = app.scrollViews["homeDashboard"]
        XCTAssertTrue(home.waitForExistence(timeout: 30), "Home never appeared")
        // In iPad portrait the reopened sidebar overlays Home (see BudgetLastDayScenarioTests).
        if UIDevice.current.userInterfaceIdiom == .pad, !home.isHittable {
            app.collectionViews["Sidebar"].staticTexts["Home"].tap()
        }
        let toggle = app.buttons["What if I spend…"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "no What if row on the hero")
        reveal(toggle, in: home)
        toggle.tap()
        XCTAssertTrue(app.textFields["whatIfAmount"].waitForExistence(timeout: 5), "the What if row didn't expand")
    }

    @MainActor
    private func focusWhatIf(_ app: XCUIApplication) {
        let field = app.textFields["whatIfAmount"]
        reveal(field, in: app.scrollViews["homeDashboard"])
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "keyboard did not appear")
        XCTAssertTrue(done(app).waitForExistence(timeout: 3), "no Done above the keyboard")
    }

    @MainActor
    private func openAddFocused(_ app: XCUIApplication) {
        let add = app.buttons["Add transaction"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add transaction button")
        add.tap()
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "no amount field")
        // A clean install's first iPhone open skips auto-focus (`isFirstEverOpen`).
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) {
            amountField(app).tap()
        }
        XCTAssertTrue(app.buttons["Next field"].waitForExistence(timeout: 5), "keyboard buttons missing on Amount")
    }

    @MainActor
    private func openCalculator(_ app: XCUIApplication) {
        app.buttons["Math operation"].tap()
        let expression = app.textFields["mathExpression"]
        XCTAssertTrue(waitForFocus(expression) && expression.isHittable, "no focused calculator field")
        for name in ["Add", "Subtract", "Multiply", "Divide", "Equal"] {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable, "\(name) not hittable")
        }
    }

    /// iPhone reaches it through a tab, iPad through its own sidebar row.
    @MainActor
    private func open(_ app: XCUIApplication, _ sidebarRow: String, tab: String) {
        if UIDevice.current.userInterfaceIdiom == .pad {
            app.collectionViews["Sidebar"].staticTexts[sidebarRow].firstMatch.tap()
        } else {
            app.tabBars.buttons[tab].tap()
        }
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in scrollView: XCUIElement) {
        _ = element.waitForExistence(timeout: 5)
        scrollUntil(atMost: 25, drag: { scrollUp(scrollView) }) { element.exists && element.isHittable }
    }

    /// From the field to the card under Safe to Spend: it grows with any blank space inside the
    /// card, and scrolling doesn't change it.
    @MainActor
    private func gapBelowField(_ app: XCUIApplication) -> CGFloat {
        let below = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'This cycle'")).firstMatch
        XCTAssertTrue(below.waitForExistence(timeout: 5), "no card under Safe to Spend")
        return below.frame.minY - app.textFields["whatIfAmount"].frame.maxY
    }

    @MainActor
    private func result(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "whatIfResult").firstMatch
    }

    @MainActor
    private func done(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["keyboardDone"].firstMatch
    }

    /// CurrencyAmountField: placeholder "0", no accessibility label of its own.
    @MainActor
    private func amountField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch
    }

    @MainActor
    private func focusedField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
    }

    private func waitForFocus(_ element: XCUIElement) -> Bool {
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: element)
        return XCTWaiter().wait(for: [focused], timeout: 5) == .completed
    }

    /// Wholly on screen: below the top chrome and above the keyboard buttons. With `mayScroll`
    /// it first drags the content, from above the buttons so the drag never lands on a key.
    @MainActor
    private func assertVisible(_ element: XCUIElement, _ app: XCUIApplication, minY: CGFloat = 50,
                               mayScroll: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let bar = done(app)
        func visible() -> Bool {
            let frame = element.frame
            // Hittable too: content scrolled under the navigation bar is inside these bounds.
            return !frame.isEmpty && frame.minY >= minY && frame.maxY <= bar.frame.minY && element.isHittable
        }
        if mayScroll {
            for _ in 0..<6 where !visible() {
                let from = app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: app.scrollViews["homeDashboard"].frame.maxX - 8, dy: bar.frame.minY - 12))
                let to = from.withOffset(CGVector(dx: 0, dy: element.frame.maxY > bar.frame.minY ? -50 : 50))
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        // Waits out the keyboard and scroll animations before judging the position.
        let settled = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in MainActor.assumeIsolated { visible() } }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 5), .completed,
                       "\(element.frame) is not visible above the keyboard button \(bar.frame)", file: file, line: line)
    }

    /// Against the keyboard's own edge: the native buttons follow it, not the form's column.
    @MainActor
    private func assertTrailing(_ button: XCUIElement, _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let keyboard = app.keyboards.firstMatch
        waitUntil("Done is not at the trailing edge: \(button.frame)", file: file, line: line) {
            !button.frame.isEmpty && abs(keyboard.frame.maxX - button.frame.maxX) < 60
        }
    }

    @MainActor
    private func assertLeading(_ previous: XCUIElement, then next: XCUIElement, _ app: XCUIApplication,
                               file: StaticString = #filePath, line: UInt = #line) {
        let keyboard = app.keyboards.firstMatch
        waitUntil("chevrons are not together at the leading edge: \(previous.frame) \(next.frame)", file: file, line: line) {
            !previous.frame.isEmpty && !next.frame.isEmpty
                && abs(previous.frame.minX - keyboard.frame.minX) < 60 && abs(next.frame.minX - previous.frame.maxX) < 40
        }
    }

    @MainActor
    private func waitUntil(_ message: @autoclosure () -> String, file: StaticString, line: UInt,
                           _ condition: @escaping @MainActor () -> Bool) {
        let met = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in MainActor.assumeIsolated { condition() } }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [met], timeout: 5), .completed, message(), file: file, line: line)
    }
}
