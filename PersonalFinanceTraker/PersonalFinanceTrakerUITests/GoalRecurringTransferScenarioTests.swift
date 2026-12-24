//
//  GoalRecurringTransferScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #471: a recurring transfer into a goal that isn't recorded automatically says so, and can be
//  switched to automatic. `-seedFixedExpenseCards` gives goal "Emergency fund" a planned-only
//  €200 transfer with one missed date. S1 and S6 (time passing) are covered by unit tests.
//

import XCTest

final class GoalRecurringTransferScenarioTests: ScenarioTestCase {

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private let seed = ["-seedFixedExpenseCards"]
    private let goalName = "Emergency fund"

    @MainActor
    func testS2_goalSaysTheTransferIsNotRecorded() throws {
        let app = launchApp(seed)
        openGoals(app)
        let card = goalCard(app)
        scrollIntoView(app, card)
        XCTAssertTrue(card.label.contains("Not recorded automatically"), "the goal card doesn't say it: \(card.label)")
        shoot(app, "S2-card")

        card.tap()
        let notice = notice(app)
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "no notice in the goal detail")
        XCTAssertTrue(notice.label.contains("isn't recorded automatically"), "unexpected notice: \(notice.label)")
        XCTAssertTrue(notice.label.contains("not recorded yet"), "no due line: \(notice.label)")
        scrollDetail(app, to: editButton(app))
        XCTAssertTrue(savedButton(app).exists, "no I saved it button")
        shoot(app, "S2-detail")
    }

    @MainActor
    func testS2b_notDueShowsNoDueLine() throws {
        let app = launchApp(seed + ["-goalTransferNotDue"])
        openGoalDetail(app)
        let notice = notice(app)
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "no notice in the goal detail")
        XCTAssertFalse(notice.label.contains("not recorded yet"), "a due line with nothing missed: \(notice.label)")
        scrollDetail(app, to: editButton(app))
        XCTAssertFalse(savedButton(app).exists, "I saved it with nothing missed")
        shoot(app, "S2b")
    }

    @MainActor
    func testS3a_recordingPastDatesGrowsTheGoalOnce() throws {
        let app = launchApp(seed)
        openGoalDetail(app)
        let before = savedCents(app)
        try turnOnAutoRecord(app, "S3a")

        let alert = app.alerts["Record past dates too?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "no question about the past dates")
        shoot(app, "S3a-alert")
        alert.buttons["Yes, record them"].tap()

        XCTAssertTrue(notice(app).waitForNonExistence(timeout: 15), "the notice stayed on an automatic transfer")
        waitForSaved(app, before + 20_000)
        shoot(app, "S3a-after")
    }

    @MainActor
    func testS3b_skippingPastDatesLeavesTheGoal() throws {
        let app = launchApp(seed)
        openGoalDetail(app)
        let before = savedCents(app)
        try turnOnAutoRecord(app, "S3b")

        let alert = app.alerts["Record past dates too?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "no question about the past dates")
        alert.buttons["No, skip them"].tap()

        XCTAssertTrue(notice(app).waitForNonExistence(timeout: 15), "the notice stayed on an automatic transfer")
        XCTAssertEqual(savedCents(app), before, "skipping the past dates changed the saved amount")
        shoot(app, "S3b-after")
    }

    @MainActor
    func testS4_suggestionSaysConfirmingAddsNothing() throws {
        let app = launchApp(seed + ["-fixedExpenseSuggestionsOnly", "-goalTransferSuggestion"])
        if isPad {
            app.collectionViews["Sidebar"].staticTexts["Recurring"].firstMatch.tap()
        } else {
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30), "Tab bar never appeared")
            app.tabBars.buttons["Plan"].tap()
        }
        let caption = app.staticTexts.matching(NSPredicate(
            format: "label == %@", "Confirming won't add money to the goal: you record each transfer yourself."
        ))
        scrollIntoView(app, caption.firstMatch)
        XCTAssertEqual(caption.count, 1, "the caption belongs to the goal suggestion alone")
        shoot(app, "S4")
        try auditAccessibility(app, "S4", screens: isPad ? "Recurring" : "Plan")
    }

    @MainActor
    func testS5_iSavedItRecordsTheTransfer() throws {
        let app = launchApp(seed)
        openGoalDetail(app)
        let before = savedCents(app)
        let saved = savedButton(app)
        scrollDetail(app, to: saved)
        saved.tap()

        let add = app.navigationBars.buttons["Add Transaction"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "the prefilled form didn't open")
        shoot(app, "S5-form")
        add.tap()

        XCTAssertTrue(saved.waitForNonExistence(timeout: 15), "I saved it stayed after saving")
        waitForSaved(app, before + 20_000)
        let notice = notice(app)
        XCTAssertTrue(notice.exists, "the notice went away: the transfer is still not automatic")
        XCTAssertFalse(notice.label.contains("not recorded yet"), "the due line stayed: \(notice.label)")
        scrollDetail(app, to: editButton(app))
        shoot(app, "S5-after")
    }

    // MARK: - Accessibility audits
    // Apart from the scenarios, so a finding on one screen doesn't stop a flow from being checked.

    @MainActor
    func testAudit_goalCard() throws {
        let app = launchApp(seed)
        openGoals(app)
        scrollIntoView(app, goalCard(app))
        if isPad {
            try auditAccessibility(app, "card", screens: "Goals")
        } else {
            try auditAccessibility(app, "card", screens: "Plan", "PlanGoalCard")
        }
    }

    @MainActor
    func testAudit_goalDetail() throws {
        let app = launchApp(seed)
        openGoalDetail(app)
        scrollDetail(app, to: editButton(app))
        try auditAccessibility(app, "detail", screens: isPad ? "Goals" : "Plan", "GoalDetail")
    }

    @MainActor
    func testAudit_switchRow() throws {
        let app = launchApp(seed)
        openGoalDetail(app)
        try turnOnAutoRecord(app, "Audit") {
            try auditAccessibility(app, "form", screens: "AddTransaction", "AutoRecordForm")
        }
    }

    @MainActor
    func testAudit_pastDatesQuestion() throws {
        let app = launchApp(seed)
        openGoalDetail(app)
        try turnOnAutoRecord(app, "Question")
        XCTAssertTrue(app.alerts["Record past dates too?"].waitForExistence(timeout: 10), "no question")
        try auditAccessibility(app, "alert", screens: "AddTransaction", "PastDatesAlert")
    }

    // MARK: - Steps

    /// iPhone: goals live on Plan. iPad: on their own pane, with the detail in the inspector.
    @MainActor
    private func openGoals(_ app: XCUIApplication) {
        if isPad {
            app.collectionViews["Sidebar"].staticTexts["Goals"].firstMatch.tap()
        } else {
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30), "Tab bar never appeared")
            app.tabBars.buttons["Plan"].tap()
        }
    }

    @MainActor
    private func openGoalDetail(_ app: XCUIApplication) {
        openGoals(app)
        let card = goalCard(app)
        scrollIntoView(app, card)
        card.tap()
        XCTAssertTrue(app.staticTexts["goalSavedAmount"].waitForExistence(timeout: 10), "the goal detail didn't open")
    }

    /// Opens the rule from the notice, turns the switch on and saves.
    @MainActor
    private func turnOnAutoRecord(
        _ app: XCUIApplication, _ scenario: String, beforeSaving: () throws -> Void = {}
    ) throws {
        let edit = editButton(app)
        scrollDetail(app, to: edit)
        edit.tap()
        let update = app.navigationBars.buttons["Update Transaction"]
        XCTAssertTrue(update.waitForExistence(timeout: 10), "the rule's form didn't open")

        let toggle = app.switches["autoRecordToggle"]
        for _ in 0..<8 where !(toggle.waitForExistence(timeout: 2) && toggle.isHittable
            && toggle.frame.maxY < app.windows.firstMatch.frame.height * 0.85) {
            dragFormUp(app, x: app.windows.firstMatch.frame.midX)
        }
        XCTAssertEqual(toggle.value as? String, "0", "the switch doesn't start off")
        // A Form row: its centre is the label, the switch sits at the trailing edge.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [on], timeout: 5), .completed, "the switch didn't turn on")
        shoot(app, "\(scenario)-form")
        try beforeSaving()
        update.tap()
    }

    // MARK: - Elements

    /// The goal's card is one button holding its texts; only it pairs the name with a percentage.
    private func goalCard(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", goalName, "%")).firstMatch
    }

    private func notice(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "plannedTransferNotice").firstMatch
    }

    private func savedButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["plannedTransferSavedButton"]
    }

    private func editButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["editRecurringTransferButton"]
    }

    /// The detail's "Saved" amount in cents, whatever the currency format.
    @MainActor
    private func savedCents(_ app: XCUIApplication) -> Int {
        let amount = app.staticTexts["goalSavedAmount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10), "no saved amount")
        return Int(amount.label.filter(\.isNumber)) ?? -1
    }

    @MainActor
    private func waitForSaved(_ app: XCUIApplication, _ cents: Int) {
        let deadline = Date.now.addingTimeInterval(15)
        while savedCents(app) != cents && Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(savedCents(app), cents, "the saved amount is wrong")
    }

    // MARK: - Scrolling

    /// Drags the screen until the element is clear of the bars at the top and bottom.
    @MainActor
    private func scrollIntoView(_ app: XCUIApplication, _ element: XCUIElement) {
        let window = app.windows.firstMatch
        func isClear() -> Bool {
            element.waitForExistence(timeout: 1) && element.isHittable
                && element.frame.maxY < window.frame.height - 100
        }
        for _ in 0..<30 where !isClear() {
            scrollUp(window)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) never became visible")
    }

    /// Scrolls the goal detail, not the screen under it: on iPad it is the inspector's column.
    @MainActor
    private func scrollDetail(_ app: XCUIApplication, to element: XCUIElement) {
        let detail = app.scrollViews.containing(.staticText, identifier: "goalSavedAmount").firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10), "no goal detail")
        let bottom = app.windows.firstMatch.frame.height - 40
        for _ in 0..<12 where !(element.exists && element.isHittable && element.frame.maxY < bottom) {
            scrollUp(detail)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) never became visible")
    }
}
