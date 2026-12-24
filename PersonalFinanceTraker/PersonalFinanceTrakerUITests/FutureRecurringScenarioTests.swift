//
//  FutureRecurringScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #472: a new recurring transaction can start on a future date. Until that day it is only an
//  upcoming item; nothing is recorded. Scenarios S1–S8 are the acceptance contract in the issue.
//

import XCTest

final class FutureRecurringScenarioTests: TravelScenarioSteps {

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private let title = "Future salary"
    private let target = Calendar.current.date(byAdding: .day, value: 4, to: .now)!

    @MainActor
    func testS1_futureStartCanBeSaved() throws {
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openAdd(app)
        fillIncome(app, repeating: true)
        pickTargetDate(app)
        XCTAssertTrue(saveButton(app).isEnabled, "S1: a future recurring transaction can't be saved")
        assertNote(app, reads: "It will be recorded on \(format(target, "d MMM yyyy")).")
        shoot(app, "S1")
        try auditForm(app, "S1")
    }

    @MainActor
    func testS2_savedRuleIsOnlyUpcoming() throws {
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openAdd(app)
        fillIncome(app, repeating: true, keepAdding: true)
        pickTargetDate(app)
        XCTAssertTrue(saveButton(app).isEnabled, "S2: a future recurring transaction can't be saved")
        saveButton(app).tap()
        // Keep adding leaves a blank form open. Its "Scheduled for" toast is gone after 1.5 s, before
        // a tap returns here, so only the unit tests read it.
        let blank = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT value CONTAINS '1'"), object: amountField(app))
        XCTAssertEqual(XCTWaiter().wait(for: [blank], timeout: 10), .completed, "S2: the form wasn't saved and cleared")
        hittable(app.buttons.matching(label("Cancel"))).tap()
        XCTAssertTrue(amountField(app).waitForNonExistence(timeout: 10), "S2: the form stayed open")
        assertOnlyUpcoming(app, "S2")
    }

    @MainActor
    func testS3_showsInHomeAndPlan() throws {
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openAdd(app)
        fillIncome(app, repeating: true)
        pickTargetDate(app)
        save(app)

        let row = element(app, containing: title)
        scrollTo(row, in: app.scrollViews.firstMatch)
        XCTAssertTrue(app.staticTexts["Next 7 days"].exists, "S3: Home has no upcoming card")
        shoot(app, "S3")

        // iPad has no Plan tab: its rules are in Recurring.
        guard !isPad else {
            openRecurring(app)
            assertRule(app, title, next: target)
            return
        }
        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 10), "S3: Plan has no Coming up")
        scrollTo(element(app, containing: title), in: app.scrollViews.firstMatch)
        shoot(app, "S3-plan")
    }

    /// The seed is a rule saved earlier whose first day is today, with nothing recorded yet.
    @MainActor
    func testS4_recordedOnceOnItsDay() throws {
        try skipInDark()
        let app = launchApp(["-seedMonthCard", "onTrack", "-seedRecurringRules", "1", "-rulesStartToday"])
        openActivity(app)
        search(app, "Rule A")
        assertOneRow(app, "Rule A", "S4")
        // iPad has a date column; iPhone groups the rows by day.
        let day = isPad ? format(.now, "d MMM yyyy") : "Today"
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", day)).firstMatch.exists, "S4: not recorded under \(day)")
        shoot(app, "S4")

        // Coming back to the app runs the recording pass again. A new search, so the row counted
        // isn't the one already on screen.
        XCUIDevice.shared.press(.home)
        app.activate()
        endSearch(app)
        search(app, "Rule A")
        assertOneRow(app, "Rule A", "S4, after coming back")
        endSearch(app)

        openRecurring(app)
        let nextMonth = Calendar.current.date(byAdding: .month, value: 1, to: .now)!
        assertRule(app, "Rule A", next: nextMonth)
    }

    @MainActor
    func testS5_repeatOffBlocksAndExplains() throws {
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openAdd(app)
        fillIncome(app, repeating: true)
        pickTargetDate(app)
        XCTAssertTrue(saveButton(app).isEnabled, "S5: can't be saved with Repeat on")

        let amount = amountField(app)
        scrollUntil(atMost: 12, drag: { dragFormDown(app) }) { amount.exists && amount.isHittable }
        focus(amount)
        hittable(app.buttons.matching(label("Repeat"))).tap()
        assertRepeat(app, "Off")
        closeKeyboard(app)
        XCTAssertFalse(saveButton(app).isEnabled, "S5: a one-off future transaction can be saved")
        assertNote(app, reads: "Choose today or an earlier date, or turn on Repeat.")
        shoot(app, "S5")
    }

    @MainActor
    func testS6_oneOffFutureIsBlocked() throws {
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openAdd(app)
        fillIncome(app, repeating: false)
        XCTAssertTrue(saveButton(app).isEnabled, "S6: can't be saved with today's date")
        pickTargetDate(app)
        XCTAssertFalse(saveButton(app).isEnabled, "S6: a one-off future transaction can be saved")
        assertNote(app, reads: "Choose today or an earlier date, or turn on Repeat.")
        shoot(app, "S6")
        try auditForm(app, "S6")
    }

    @MainActor
    func testS7_startingTodayIsRecordedNow() throws {
        try skipInDark()
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openAdd(app)
        fillIncome(app, repeating: true)
        save(app)
        openActivity(app)
        search(app, title)
        assertOneRow(app, title, "S7")
        shoot(app, "S7")
    }

    @MainActor
    func testS8_fromRecurring() throws {
        try skipInDark()
        let app = launchApp(["-seedMonthCard", "onTrack"])
        openRecurring(app)
        if isPad {
            // The sidebar's shared form: Repeat starts off there.
            openAdd(app)
            fillIncome(app, repeating: true)
        } else {
            app.buttons["Add Recurring Transaction"].firstMatch.tap()
            fillIncome(app, repeating: false, startsRepeating: true)
        }
        pickTargetDate(app)
        XCTAssertTrue(saveButton(app).isEnabled, "S8: can't be saved from Recurring")
        save(app)
        assertRule(app, title, next: target)
        closeRecurring(app)
        assertOnlyUpcoming(app, "S8")
    }

    // MARK: - Steps

    /// The extra screen names keep the known issues of this form to the passes that report them.
    @MainActor
    private func auditForm(_ app: XCUIApplication, _ scenario: String) throws {
        try auditAccessibility(app, scenario, screens:
            variant.hasSuffix("axxxl") ? "AddTransactionDateNoteAX" : "AddTransactionDateNote",
            "\(isPad ? "ipad" : "iphone")-\(variant)-AddTransaction\(scenario)", "AddTransaction", "Home")
    }

    @MainActor
    private func openAdd(_ app: XCUIApplication) {
        let add = app.buttons["Add transaction"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "no Add transaction button")
        add.tap()
    }

    /// Everything but the date. `repeating` taps Repeat, which only the amount's keyboard bar has.
    @MainActor
    private func fillIncome(_ app: XCUIApplication, repeating: Bool, startsRepeating: Bool = false, keepAdding: Bool = false) {
        let amount = amountField(app)
        focus(amount)
        amount.typeText("1500")
        let repeatToggle = hittable(app.buttons.matching(label("Repeat")))
        if repeating { repeatToggle.tap() }
        assertRepeat(app, repeating || startsRepeating ? "On" : "Off")
        if keepAdding { hittable(app.buttons.matching(label("Keep adding"))).tap() }
        closeKeyboard(app)
        app.segmentedControls.buttons["Income"].firstMatch.tap()
        let category = categoryStrip(app).buttons.matching(NSPredicate(format: "NOT label CONTAINS 'More'")).firstMatch
        scrollUntil(atMost: 12, drag: { dragFormOn(app) }) { category.exists && category.isHittable }
        category.tap()
        let note = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Name (optional)'")).firstMatch
        scrollUntil(atMost: 12, drag: { dragFormOn(app) }) { note.exists }
        focus(note)
        note.typeText(title)
        closeKeyboard(app)
    }

    @MainActor
    private func assertRepeat(_ app: XCUIApplication, _ value: String) {
        let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value),
                                              object: app.buttons.matching(label("Repeat")).firstMatch)
        XCTAssertEqual(XCTWaiter().wait(for: [state], timeout: 5), .completed, "Repeat isn't \(value)")
    }

    @MainActor
    private func closeKeyboard(_ app: XCUIApplication) {
        app.buttons["keyboardDone"].firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed up")
    }

    /// Opens the compact picker's calendar, turns the page if needed and taps the day.
    @MainActor
    private func pickTargetDate(_ app: XCUIApplication) {
        let picker = app.datePickers.firstMatch
        scrollUntil(atMost: 12, drag: { dragFormOn(app) }) { picker.exists && picker.isHittable }
        picker.buttons.firstMatch.tap()
        let next = app.buttons["Next Month"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the calendar didn't open")
        if !Calendar.current.isDate(target, equalTo: .now, toGranularity: .month) { next.tap() }
        let day = app.buttons
            .matching(NSPredicate(format: "label MATCHES %@", "(.*[^0-9])?\(format(target, "d MMMM"))([^0-9].*)?")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5), "no \(format(target, "d MMMM")) in the calendar")
        day.tap()
        // A tap outside closes the calendar, but it must land on the form, where its title is: above
        // iPhone's sheet it does nothing, and beside iPad's right-hand panel it closes the form.
        app.coordinate(withNormalizedOffset: isPad ? CGVector(dx: 0.655, dy: 0.045) : CGVector(dx: 0.5, dy: 0.115)).tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 5), "the calendar stayed open")
    }

    @MainActor
    private func dragFormDown(_ app: XCUIApplication) { formDrag(app, from: 0.2, to: 0.5) }

    /// Not the shared `dragFormUp`: it measures the category strip, which isn't in the tree while
    /// it is far off screen, as below the Repeat rows at the largest text size.
    @MainActor
    private func dragFormOn(_ app: XCUIApplication) { formDrag(app, from: 0.45, to: 0.15) }

    @MainActor
    private func formDrag(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
        let x: CGFloat = isPad ? 0.85 : 0.5
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: start))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: end)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    @MainActor
    private func saveButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(label("Add Transaction")).firstMatch
    }

    @MainActor
    private func save(_ app: XCUIApplication) {
        let button = saveButton(app)
        XCTAssertTrue(button.isEnabled, "the form can't be saved")
        button.tap()
        XCTAssertTrue(amountField(app).waitForNonExistence(timeout: 10), "the form stayed open")
    }

    @MainActor
    private func assertNote(_ app: XCUIApplication, reads text: String) {
        let note = app.staticTexts["dateNote"].firstMatch
        scrollUntil(atMost: 6, drag: { dragFormOn(app) }) { note.exists && note.isHittable }
        XCTAssertTrue(note.exists, "no note under the date")
        XCTAssertEqual(note.label, text)
    }

    /// Nothing in Activity; the rule in Recurring, with its first date.
    @MainActor
    private func assertOnlyUpcoming(_ app: XCUIApplication, _ scenario: String) {
        openActivity(app)
        search(app, title)
        XCTAssertTrue(element(app, containing: "No Results").waitForExistence(timeout: 10), "\(scenario): it was recorded before its date")
        shoot(app, "\(scenario)-activity")
        endSearch(app)
        openRecurring(app)
        assertRule(app, title, next: target)
        shoot(app, scenario)
    }

    /// Search, not the visible list: the list is lazy, so a row further down would go unnoticed.
    @MainActor
    private func search(_ app: XCUIApplication, _ text: String) {
        let field = app.searchFields.firstMatch
        // iPhone keeps the field above the list until it is pulled down.
        if !field.waitForExistence(timeout: 3) { app.swipeDown() }
        // iPad has no Cancel, so an earlier search is still there. Clearing it drops the keyboard focus.
        let clear = field.buttons["Clear text"].firstMatch
        if clear.exists { clear.tap() }
        focus(field)
        field.typeText(text)
    }

    /// The search bar hides the tab bar and the sidebar's selection until it is closed.
    @MainActor
    private func endSearch(_ app: XCUIApplication) {
        for name in ["Cancel", "Close", "close"] {
            let button = app.buttons[name].firstMatch
            if button.exists && button.isHittable { button.tap(); break }
        }
    }

    /// Exactly one row with this name, and still one a moment later.
    @MainActor
    private func assertOneRow(_ app: XCUIApplication, _ title: String, _ scenario: String) {
        // The search field holds the name too, but as its value, not its label.
        let rows = app.cells.containing(label(containing: title))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), "\(scenario): nothing was recorded")
        let second = rows.element(boundBy: 1)
        XCTAssertFalse(second.waitForExistence(timeout: 3), "\(scenario): recorded more than once")
    }

    @MainActor
    private func assertRule(_ app: XCUIApplication, _ title: String, next date: Date) {
        let row = app.buttons.matching(label(containing: title)).firstMatch
        _ = row.waitForExistence(timeout: 5)
        scrollUntil(atMost: 6, drag: { app.swipeUp() }) { row.exists && row.isHittable }
        XCTAssertTrue(row.exists, "\(title) isn't in Recurring")
        XCTAssertTrue(row.label.contains("next \(format(date, "d MMM"))"), "the row reads: \(row.label)")
    }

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

    /// iPhone only: Recurring is a sheet there, and a permanent pane on iPad.
    @MainActor
    private func closeRecurring(_ app: XCUIApplication) {
        guard !isPad else { return }
        let close = app.buttons["Close"]
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "the Recurring sheet didn't close")
    }

    @MainActor
    private func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(label(containing: text)).firstMatch
    }

    private func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IE")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
