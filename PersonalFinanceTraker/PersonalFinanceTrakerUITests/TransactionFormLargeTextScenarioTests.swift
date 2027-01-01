//
//  TransactionFormLargeTextScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #271, #272, #273, #274, #474: the Add/Edit Transaction form at large text sizes. The amount
//  and its currency symbol scale and are announced "Amount"; at accessibility sizes the
//  categories are full-width rows (strip and More sheet); the top bar holds a short title and
//  an icon-only Cancel. The trip footer and the Date / "Choose which one" rows come out clean
//  of the audit through the other scenario classes that open them, with their entries removed.
//  S1–S4 force their own text size, so they skip the large-text pass; S5 runs at each pass's size.
//

import XCTest

final class TransactionFormLargeTextScenarioTests: ScenarioTestCase {

    private static let accessibilitySize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let defaultSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    @MainActor
    func testS1_amountScalesAndIsAnnounced() throws {
        try skipInLargeText()
        let app = launchApp(Self.accessibilitySize)
        openAdd(app)
        let amount = amountField(app)
        XCTAssertEqual(amount.label, "Amount", "the amount field has no VoiceOver label")
        // 44 pt at the default size is a 53 pt line; at AX-XXXL it is about 90.
        XCTAssertGreaterThan(amount.frame.height, 70, "the amount didn't scale with the text size")
        shoot(app, "S1")
        try auditAccessibility(app, "S1", screens: "AddTransaction", "Home")

        // The value comes after the audit: the keyboard would be on screen during it.
        // The first tap after the audit is sometimes lost, so retry until the keyboard is up.
        for _ in 0..<3 where !app.keyboards.firstMatch.exists {
            amount.tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 3)
        }
        amount.typeText("12")
        let read = NSPredicate(format: "value CONTAINS '12'")
        let value = XCTNSPredicateExpectation(predicate: read, object: amount)
        XCTAssertEqual(XCTWaiter().wait(for: [value], timeout: 5), .completed,
                       "the field doesn't read its value: \(amount.value as? String ?? "nil")")
    }

    @MainActor
    func testS2_categoriesStayAStripAtDefaultSize() throws {
        try skipInLargeText()
        let app = launchApp(Self.defaultSize)
        openAdd(app)
        let (first, second) = try firstTwoChips(app)
        XCTAssertLessThan(abs(first.frame.minY - second.frame.minY), 2, "S2: chips are not side by side")
        XCTAssertGreaterThan(second.frame.minX, first.frame.maxX - 1, "S2: chips overlap")
        XCTAssertLessThan(first.frame.width, 130, "S2: a chip got wider than the strip's chips")
        hideKeyboard(app)
        shoot(app, "S2")
        try auditAccessibility(app, "S2", screens: "AddTransaction", "Home")
    }

    @MainActor
    func testS3_categoriesAreRowsAtAccessibilitySize() throws {
        try skipInLargeText()
        let app = launchApp(Self.accessibilitySize)
        openAdd(app)
        let (first, second) = try firstTwoChips(app)
        let width = categoryStrip(app).frame.width
        XCTAssertGreaterThanOrEqual(second.frame.minY, first.frame.maxY - 1, "S3: chips are not stacked")
        XCTAssertGreaterThan(first.frame.width, width * 0.8, "S3: a category isn't a full-width row")
        hideKeyboard(app)
        shoot(app, "S3")
        try auditAccessibility(app, "S3", screens: "AddTransaction", "Home", isPad ? "IPadCategoryRowsAX" : "AddTransaction")
    }

    @MainActor
    func testS4_moreSheetIsOneColumnAtAccessibilitySize() throws {
        try skipInLargeText()
        let app = launchApp(Self.accessibilitySize)
        openAdd(app)
        let more = categoryStrip(app).buttons.matching(NSPredicate(format: "label CONTAINS 'More'")).firstMatch
        scrollToMoreChip(app, more)
        XCTAssertTrue(more.isHittable, "S4: More never scrolled into view")
        more.tap()
        XCTAssertTrue(app.navigationBars["Category"].waitForExistence(timeout: 5), "S4: the category sheet did not open")

        let grid = app.scrollViews["categoryPickerGrid"]
        let chips = grid.buttons.allElementsBoundByIndex
        XCTAssertGreaterThan(chips.count, 1, "S4: no categories in the sheet")
        XCTAssertGreaterThan(chips[0].frame.width, grid.frame.width * 0.8, "S4: a category isn't a full-width row")
        XCTAssertGreaterThanOrEqual(chips[1].frame.minY, chips[0].frame.maxY - 1, "S4: categories are not one column")
        expandCategorySheet(app)
        shoot(app, "S4")
        try auditAccessibility(app, "S4", screens: "CategoryPicker", "AddTransaction", "Home")
    }

    @MainActor
    func testS5_topBarHoldsShortTitleAndIconCancel() throws {
        try XCTSkipIf(isPad, "iPad shows the form in the inspector, with no top bar of its own")
        // The pass's own text size: default, dark and AX-XXXL all run this scenario.
        let app = launchApp()
        openAdd(app)
        let bar = app.navigationBars["Add"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "S5: the bar's title isn't the short one")
        XCTAssertTrue(bar.staticTexts["Add"].exists, "S5: no title text in the bar")
        let cancel = bar.buttons["Cancel"]
        XCTAssertTrue(cancel.exists && cancel.isHittable, "S5: no Cancel button, or it isn't reachable")
        XCTAssertEqual(cancel.staticTexts.count, 0, "S5: Cancel still shows a word")
        shoot(app, "S5")
        try auditAccessibility(app, "S5", screens: "AddTransaction", "Home")
        cancel.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "S5: Cancel didn't close the form")
    }

    // MARK: - Steps

    /// Opens Add Transaction and waits for its amount field.
    @MainActor
    private func openAdd(_ app: XCUIApplication) {
        let add = app.buttons["Add transaction"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add transaction button")
        add.tap()
        XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "the form never opened")
    }

    /// The strip's first two category buttons (More comes last), scrolled to.
    @MainActor
    private func firstTwoChips(_ app: XCUIApplication) throws -> (XCUIElement, XCUIElement) {
        let strip = categoryStrip(app)
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no category strip")
        let labels = strip.buttons.allElementsBoundByIndex.map(\.label).filter { $0 != "More" }
        let first = strip.buttons[try XCTUnwrap(labels.first, "no category button")]
        let second = strip.buttons[try XCTUnwrap(labels.dropFirst().first, "only one category button")]
        XCTAssertTrue(scrollUntil(atMost: 8, drag: { dragFormUp(app) }) { first.exists && first.isHittable },
                      "the first category never scrolled into view")
        return (first, second)
    }

    /// The amount focuses itself on open; the keyboard would cover the rows under audit.
    @MainActor
    private func hideKeyboard(_ app: XCUIApplication) {
        let done = app.buttons["keyboardDone"].firstMatch
        if done.exists { done.tap() }
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
    }

    private func amountField(_ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch
    }
}
