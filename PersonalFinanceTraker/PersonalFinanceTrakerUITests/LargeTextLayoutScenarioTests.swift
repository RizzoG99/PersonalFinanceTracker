//
//  LargeTextLayoutScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #350, #409, #413: at accessibility text sizes the summary cards stack and iPad Home is one
//  column, so words and amounts stay whole. #379, #491: "See all" is 44 × 44 pt to tap.
//  S1–S3 force the largest text size, so they also run in the default-size passes, in dark too.
//

import XCTest

final class LargeTextLayoutScenarioTests: TravelScenarioSteps {

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    /// One line at the largest text size is about 50 pt (caption) or 63 pt (headline).
    private static let oneLine: CGFloat = 80
    private static let twoLines: CGFloat = 130

    @MainActor
    func testS1_activityCardsKeepWordsWhole() throws {
        try XCTSkipIf(isPad, "iPad's Activity is a table, without these cards")
        let app = launchApp(Self.largestText)
        openActivity(app)
        let income = app.staticTexts["Income"].firstMatch
        let expenses = app.staticTexts["Expenses"].firstMatch
        XCTAssertTrue(income.waitForExistence(timeout: 10), "S1: no Income card")
        shoot(app, "S1")

        assertHeight(income, atMost: Self.oneLine)
        assertWholeTotal(app, under: income)
        // The list is lazy: the second card may start below the fold.
        scrollUntil(atMost: 4, drag: { shortDrag(app) }) { expenses.exists && expenses.isHittable }
        assertHeight(expenses, atMost: Self.oneLine)
        assertWholeTotal(app, under: expenses)
        assertStacked(income, above: expenses)
        try auditAccessibility(app, "S1", screens: "Activity", "ActivityDayHeader")

        let row = app.descendants(matching: .any).matching(label(containing: "Morning coffee")).firstMatch
        XCTAssertTrue(scrollUntil(atMost: 6, drag: { shortDrag(app) }) { row.exists && row.isHittable },
                      "S1: no transaction can be reached under the cards")
        shoot(app, "S1-list")
    }

    @MainActor
    func testS2_recurringCardsKeepWordsWhole() throws {
        let app = launchApp(["-seedRecurringRules", "2"] + Self.largestText)
        openRecurring(app)
        let active = app.staticTexts["Active"].firstMatch
        let spend = app.staticTexts["Monthly spend"].firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 10), "S2: no Active card")
        XCTAssertTrue(spend.waitForExistence(timeout: 5), "S2: no Monthly spend card")
        shoot(app, "S2")
        assertHeight(active, atMost: Self.oneLine)
        // Two words: the line may break between them, not inside one.
        assertHeight(spend, atMost: Self.twoLines)
        assertHeight(app.staticTexts["-€20.00"].firstMatch, atMost: Self.oneLine)
        assertStacked(active, above: spend)
        try auditAccessibility(app, "S2", screens: "Recurring")
    }

    @MainActor
    func testS3_iPadHomeIsOneColumn() throws {
        try XCTSkipUnless(isPad, "iPhone's Home is always one column")
        let app = launchApp(["-seedPendingCheckIn"] + Self.largestText)
        try hideSidebar(app)
        let left = app.staticTexts["Safe to Spend"].firstMatch.frame.minX
        let home = app.scrollViews["homeDashboard"]
        for title in ["Financial Pulse", "Recent Transactions"] {
            let heading = app.staticTexts[title].firstMatch
            scrollTo(heading, in: home)
            XCTAssertEqual(heading.frame.minX, left, accuracy: 60, "S3: '\(title)' is in a second column")
        }
        // Past the heading, so the rows' own amounts are in the tree, not just the quick-log button's.
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Morning coffee' AND NOT label BEGINSWITH 'Log'")).firstMatch
        scrollTo(row, in: home)
        shoot(app, "S3")
        let name = row.staticTexts["Morning coffee"].firstMatch
        XCTAssertEqual(name.frame.minX, left, accuracy: 80, "S3: the rows float in the middle of the card")
        assertHeight(name, atMost: Self.oneLine)
        assertHeight(row.staticTexts["-€3.50"].firstMatch, atMost: Self.oneLine)
        try auditAccessibility(app, "S3", screens: "Home")
    }

    @MainActor
    func testS4_seeAllIsEasyToTap() throws {
        try skipInDark()
        // Larger text only makes the target bigger.
        try skipInLargeText()
        let app = launchApp(["-seedRecurringRules", "1", "-rulesDueSoon"])
        let home = app.scrollViews["homeDashboard"]
        XCTAssertTrue(home.waitForExistence(timeout: 60), "S4: Home never appeared")
        let seeAll = app.buttons["See all"].firstMatch
        scrollTo(seeAll, in: home)
        assertFullSizeTarget(seeAll)
        shoot(app, "S4")
        try auditAccessibility(app, "S4", screens: "Home", isPad ? "IPadUpcoming" : "Home")

        scrollTo(seeAll, in: home)
        tapNearTop(seeAll)
        if isPad {
            XCTAssertTrue(app.staticTexts["Monthly spend"].waitForExistence(timeout: 10), "S4: Recurring didn't open")
            return
        }
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 10), "S4: Plan didn't open")
        let planSeeAll = hittable(app.buttons.matching(label("See all")))
        assertFullSizeTarget(planSeeAll)
        // Same header, same fix.
        assertFullSizeTarget(app.buttons["Manage"].firstMatch)
        shoot(app, "S4-plan")
        tapNearTop(planSeeAll)
        XCTAssertTrue(app.staticTexts["Monthly spend"].waitForExistence(timeout: 10), "S4: Recurring didn't open from Plan")
    }

    /// Regression guard: green before the fix too.
    @MainActor
    func testS5_defaultSizeKeepsItsLayout() throws {
        try skipInLargeText()
        let app = launchApp(["-seedPendingCheckIn"])
        if isPad {
            try hideSidebar(app)
            let balance = app.staticTexts["Safe to Spend"].firstMatch.frame
            let window = app.windows.firstMatch.frame
            let headings = ["This cycle", "Financial Pulse", "Recent Transactions"].map { app.staticTexts[$0].firstMatch }
            XCTAssertTrue(headings.contains { $0.exists && $0.frame.minX > max(balance.maxX, window.midX - 20) },
                          "S5: Home lost its second column")
            shoot(app, "S5")
            return
        }
        openActivity(app)
        let income = app.staticTexts["Income"].firstMatch
        XCTAssertTrue(income.waitForExistence(timeout: 10), "S5: no Income card")
        XCTAssertEqual(income.frame.midY, app.staticTexts["Expenses"].firstMatch.frame.midY, accuracy: 2, "S5: the cards aren't side by side")
        shoot(app, "S5")
    }

    // MARK: - Steps

    @MainActor
    private func openRecurring(_ app: XCUIApplication) {
        if isPad {
            app.collectionViews["Sidebar"].staticTexts["Recurring"].firstMatch.tap()
        } else {
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30), "no tab bar")
            app.tabBars.buttons["Plan"].tap()
            hittable(app.buttons.matching(label("See all"))).tap()
        }
    }

    /// Short, so a card taller than half the screen isn't skipped.
    @MainActor
    private func shortDrag(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Inside the 44 pt target but above the text, where the old button ended.
    @MainActor
    private func tapNearTop(_ button: XCUIElement) {
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 3)).tap()
    }

    @MainActor
    private func assertHeight(_ text: XCUIElement, atMost limit: CGFloat) {
        XCTAssertTrue(text.exists, "\(text) isn't on screen")
        XCTAssertLessThanOrEqual(text.frame.height, limit, "'\(text.label)' breaks over several lines")
    }

    /// The card's own total, right below its title. By position: the value moves with the month.
    @MainActor
    private func assertWholeTotal(_ app: XCUIApplication, under title: XCUIElement) {
        let below = title.frame.maxY
        let total = app.staticTexts.matching(label(beginningWith: "€")).allElementsBoundByIndex
            .first { (below - 10...below + 40).contains($0.frame.minY) }
        guard let total else { return XCTFail("no total under '\(title.label)'") }
        assertHeight(total, atMost: Self.oneLine)
    }

    @MainActor
    private func assertStacked(_ top: XCUIElement, above bottom: XCUIElement) {
        XCTAssertGreaterThan(bottom.frame.minY, top.frame.maxY, "'\(bottom.label)' isn't under '\(top.label)'")
    }

    @MainActor
    private func assertFullSizeTarget(_ button: XCUIElement) {
        XCTAssertTrue(button.exists, "\(button) isn't on screen")
        // 0.01 absorbs floating-point noise: an exact 44 pt frame reads back as 43.99999999999994.
        XCTAssertGreaterThanOrEqual(button.frame.width, 43.99, "'\(button.label)' is too narrow to tap")
        XCTAssertGreaterThanOrEqual(button.frame.height, 43.99, "'\(button.label)' is too short to tap")
    }
}
