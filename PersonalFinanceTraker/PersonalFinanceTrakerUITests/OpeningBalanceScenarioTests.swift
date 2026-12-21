//
//  OpeningBalanceScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #197: "I had €X on day Y" gives Home a real balance. `-seedOpeningBalance set` starts from
//  €1,500 ten days ago, with two transactions before the end of that day (ignored) and three
//  after it, which make €1,234.00.
//

import XCTest

final class OpeningBalanceScenarioTests: TravelScenarioSteps {

    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static let seeded = ["-seedOpeningBalance", "set"]
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    @MainActor
    func testS1_homeAsksForTheBalanceAndShowsIt() throws {
        let app = launchApp()
        let card = showCard(app)
        XCTAssertTrue(card.label.contains("Set your balance"), "S1: no prompt: \(card.label)")
        shoot(app, "S1-prompt")
        try auditAccessibility(app, "S1-prompt", screens: "Home")

        card.tap()
        let save = app.buttons["Save balance"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), "S1: the editor never opened")
        XCTAssertFalse(save.isEnabled, "S1: an empty first balance can be saved")
        type("1500", in: app)
        shoot(app, "S1-editor")
        closeKeyboard(app) // its keys would be audited too
        try auditEditor(app, "S1-editor")
        saveBalance(app)
        waitForBalance(app, "€1,500.00", "S1")
        shoot(app, "S1")
    }

    @MainActor
    func testS2_anExpenseLowersTheBalance() throws {
        try skipInDark()
        let app = launchApp(Self.seeded)
        waitForBalance(app, "€1,234.00", "S2")
        tapEntry(app.buttons["Add transaction"].firstMatch, app)
        addHotelExpense(app, amount: "20")
        waitForBalance(app, "€1,214.00", "S2")
        shoot(app, "S2")
    }

    @MainActor
    func testS3_onlyLaterTransactionsCount() throws {
        let app = launchApp(Self.seeded)
        waitForBalance(app, "€1,234.00", "S3")
        XCTAssertTrue(card(app).label.contains("started at €1,500.00"), "S3: no starting point: \(card(app).label)")
        shoot(app, "S3")
        try auditAccessibility(app, "S3", screens: "Home")
    }

    @MainActor
    func testS4_updatingStartsAgainOnlyWhenSomethingIsTyped() throws {
        try skipInDark()
        let app = launchApp(Self.seeded)
        waitForBalance(app, "€1,234.00", "S4")
        let before = card(app).label
        let safeToSpend = self.safeToSpend(app)

        openEditor(app)
        XCTAssertEqual(amount(app).placeholderValue, "1,500", "S4: the amount entered before isn't the placeholder")
        shoot(app, "S4-editor")
        saveBalance(app)
        XCTAssertEqual(showCard(app).label, before, "S4: saving without typing changed the balance")

        openEditor(app)
        type("1000", in: app)
        saveBalance(app)
        waitForBalance(app, "€1,000.00", "S4")
        let today = Date.now.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "en_IE")))
        XCTAssertTrue(card(app).label.contains("Since \(today)"), "S4: it doesn't start from today: \(card(app).label)")
        XCTAssertEqual(self.safeToSpend(app), safeToSpend, "S4: Safe to Spend changed")
        shoot(app, "S4")
    }

    @MainActor
    func testS5_removingBringsThePromptBack() throws {
        try skipInDark()
        let app = launchApp(Self.seeded)
        openEditor(app)
        closeKeyboard(app)
        let remove = app.buttons["Remove balance"].firstMatch
        XCTAssertTrue(scrollUntil(atMost: 5, drag: { app.swipeUp() }) { remove.exists && remove.isHittable },
                      "S5: Remove balance can't be reached")
        remove.tap()
        waitForCard(app, containing: "Set your balance", "S5")
        shoot(app, "S5")
    }

    @MainActor
    func testS6_settingsShowsChangesAndErasesIt() throws {
        try skipInDark()
        let app = launchApp(Self.seeded)
        openSettings(app)
        let row = app.buttons["openingBalanceRow"]
        scrollSettings(app, to: row)
        XCTAssertTrue(row.label.contains("€1,500.00"), "S6: Settings doesn't show the balance: \(row.label)")
        shoot(app, "S6")
        try auditAccessibility(app, "S6", screens: "Settings")

        // The audit changes the text size, which leaves the form anywhere: start from its top.
        leaveSettings(app)
        openSettings(app)
        scrollSettings(app, to: row)
        row.tap()
        type("900", in: app)
        saveBalance(app)
        wait(for: row, toContain: "€900.00", "S6")

        let erase = app.buttons["Delete All Data"]
        scrollSettings(app, to: erase)
        erase.tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Enter your PIN"].waitForExistence(timeout: 10), "S6: no PIN request")
        for digit in ["1", "2", "3", "4"] { hittable(app.buttons.matching(label(digit))).tap() }
        let done = app.alerts.buttons["OK"]
        XCTAssertTrue(done.waitForExistence(timeout: 15), "S6: the data wasn't deleted")
        done.tap()

        // iPhone's Settings closes with the alert; start again from the top on both.
        if isPad { tapEntry(sidebarEntry("Home", app), app) }
        XCTAssertTrue(app.scrollViews["homeDashboard"].waitForExistence(timeout: 10), "S6: no Home")
        openSettings(app)
        scrollSettings(app, to: row)
        XCTAssertTrue(row.label.contains("Not set"), "S6: the balance survived Delete All Data: \(row.label)")
        shoot(app, "S6-erased")
    }

    @MainActor
    func testS7_hiddenAmountsStayHidden() throws {
        let app = launchApp(Self.seeded)
        waitForBalance(app, "€1,234.00", "S7")
        scrollToTop(app)
        hittable(app.buttons.matching(label("Hide amounts"))).tap()
        waitForCard(app, containing: "Amount hidden", "S7")
        assertNothingReadable(app, "Home")
        shoot(app, "S7")
        try auditAccessibility(app, "S7", screens: "Home")

        openEditor(app)
        assertNothingReadable(app, "the editor")
        shoot(app, "S7-editor")

        // Typed text is readable only while the field has the keyboard, and isn't lost.
        type("4321", in: app)
        closeKeyboard(app)
        XCTAssertEqual(amount(app).value as? String, "Amount hidden", "S7: the typed amount is announced")
        assertNothingReadable(app, "the editor", figures: ["4321", "4,321"])
        shoot(app, "S7-typed")
        focus(amount(app))
        XCTAssertEqual(amount(app).value as? String, "4321", "S7: the typed amount was lost")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(amount(app).waitForNonExistence(timeout: 10), "S7: the editor stayed open")

        openSettings(app)
        let row = app.buttons["openingBalanceRow"]
        scrollSettings(app, to: row)
        assertNothingReadable(app, "Settings")
        shoot(app, "S7-settings")
        leaveSettings(app)

        _ = showCard(app)
        scrollToTop(app)
        hittable(app.buttons.matching(label("Show amounts"))).tap()
        waitForBalance(app, "€1,234.00", "S7")
    }

    @MainActor
    func testS8_changingCurrencyConvertsTheBalance() throws {
        try skipInDark()
        let app = launchApp(Self.seeded)
        waitForBalance(app, "€1,234.00", "S8")
        openSettings(app)
        let currency = app.buttons.matching(label(beginningWith: "Currency")).firstMatch
        scrollSettings(app, to: currency)
        currency.tap()
        hittable(app.buttons.matching(label("USD"))).tap()
        leaveSettings(app)
        // The app's fixed rate: 1,234 × 1.08.
        waitForBalance(app, "$1,332.72", "S8")
        XCTAssertTrue(card(app).label.contains("started at $1,620.00"), "S8: the starting amount wasn't converted: \(card(app).label)")
        shoot(app, "S8")
    }

    /// The card is one combined element, so whether the amount is whole is checked by the audit's
    /// clipping finding and by the screenshot.
    @MainActor
    func testS9_negativeBalanceAtTheLargestText() throws {
        try skipInLargeText()
        let app = launchApp(["-seedOpeningBalance", "negative"] + Self.largestText)
        waitForBalance(app, "-€120.00", "S9")
        shoot(app, "S9")
        try auditAccessibility(app, "S9", screens: "Home")
        openEditor(app)
        closeKeyboard(app)
        shoot(app, "S9-editor")
        try auditEditor(app, "S9-editor")
    }

    // MARK: - Steps

    @MainActor
    private func card(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["accountBalanceCard"].firstMatch
    }

    /// The card, scrolled into view.
    @MainActor
    private func showCard(_ app: XCUIApplication) -> XCUIElement {
        let home = app.scrollViews["homeDashboard"]
        XCTAssertTrue(home.waitForExistence(timeout: 60), "Home never appeared")
        XCTAssertTrue(card(app).waitForExistence(timeout: 10), "no balance card on Home")
        scrollTo(card(app), in: home)
        return card(app)
    }

    @MainActor
    private func waitForCard(_ app: XCUIApplication, containing text: String, _ scenario: String) {
        wait(for: showCard(app), toContain: text, scenario)
    }

    /// The live amount, which the card reads right after its title: the "started at" amount further
    /// on must not pass for it.
    @MainActor
    private func waitForBalance(_ app: XCUIApplication, _ amount: String, _ scenario: String) {
        waitForCard(app, containing: "Balance, \(amount), Since", scenario)
    }

    @MainActor
    private func wait(for element: XCUIElement, toContain text: String, _ scenario: String) {
        let shown = XCTNSPredicateExpectation(predicate: label(containing: text), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 15), .completed,
                       "\(scenario): expected '\(text)', found '\(element.exists ? element.label : "nothing")'")
    }

    @MainActor
    private func amount(_ app: XCUIApplication) -> XCUIElement {
        app.textFields["openingBalanceAmount"]
    }

    @MainActor
    private func openEditor(_ app: XCUIApplication) {
        showCard(app).tap()
        XCTAssertTrue(amount(app).waitForExistence(timeout: 10), "the editor never opened")
    }

    /// iPhone only: on iPad the audit also reports Home's text behind the sheet, with no element to
    /// tell it apart by (#269). The editor is the same view.
    @MainActor
    private func auditEditor(_ app: XCUIApplication, _ scenario: String) throws {
        if !isPad { try auditAccessibility(app, scenario, screens: "BalanceEditor") }
    }

    @MainActor
    private func type(_ text: String, in app: XCUIApplication) {
        focus(amount(app))
        amount(app).typeText(text)
    }

    @MainActor
    private func saveBalance(_ app: XCUIApplication) {
        app.buttons["Save balance"].tap()
        XCTAssertTrue(amount(app).waitForNonExistence(timeout: 10), "the editor stayed open")
    }

    /// The field takes the keyboard by itself when the editor opens.
    @MainActor
    private func closeKeyboard(_ app: XCUIApplication) {
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the field didn't take the keyboard")
        let done = app.buttons["keyboardDone"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "no Done above the keyboard")
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed up")
    }

    /// The hero's reading: "€…, until …".
    @MainActor
    private func safeToSpend(_ app: XCUIApplication) -> String {
        let hero = app.scrollViews["homeDashboard"].descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'until ' AND label CONTAINS '€'")).firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 10), "no Safe to Spend figure")
        return hero.label
    }

    @MainActor
    private func assertNothingReadable(_ app: XCUIApplication, _ place: String,
                                       figures: [String] = ["1,234", "1234", "1,500", "1500"]) {
        for figure in figures {
            let readable = app.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@ OR placeholderValue CONTAINS %@", figure, figure, figure))
            XCTAssertEqual(readable.count, 0, "S7: \(figure) can be read in \(place)")
        }
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        if !isPad { scrollToTop(app) }
        tapEntry(isPad ? sidebarEntry("Settings", app) : app.buttons["Open profile"].firstMatch, app)
        XCTAssertTrue(app.segmentedControls.buttons["Auto"].waitForExistence(timeout: 10), "Settings never opened")
    }

    @MainActor
    private func leaveSettings(_ app: XCUIApplication) {
        if isPad {
            tapEntry(sidebarEntry("Home", app), app)
        } else {
            hittable(app.buttons.matching(label("Close"))).tap()
        }
    }

    @MainActor
    private func sidebarEntry(_ name: String, _ app: XCUIApplication) -> XCUIElement {
        app.collectionViews["Sidebar"].staticTexts[name].firstMatch
    }

    /// Taps a way into another screen once it can take the tap, reopening iPad's sidebar first if
    /// it was put away.
    @MainActor
    private func tapEntry(_ entry: XCUIElement, _ app: XCUIApplication) {
        if isPad, !isReady(entry, timeout: 5), app.buttons["Show Sidebar"].exists {
            app.buttons["Show Sidebar"].firstMatch.tap()
        }
        XCTAssertTrue(isReady(entry, timeout: 15), "\(entry) can't be tapped")
        entry.tap()
    }

    @MainActor
    private func isReady(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND isHittable == true"), object: element)
        return XCTWaiter().wait(for: [ready], timeout: timeout) == .completed
    }

    /// Home's header (Hide amounts, Open profile) scrolls away with the card in view.
    @MainActor
    private func scrollToTop(_ app: XCUIApplication) {
        let home = app.scrollViews["homeDashboard"]
        let header = app.buttons.matching(NSPredicate(format: "label IN {'Hide amounts', 'Show amounts'}")).firstMatch
        XCTAssertTrue(scrollUntil(drag: { home.swipeDown() }) { header.exists && header.isHittable }, "Home's header never came back")
    }

    /// Short drags in the Settings column by screen position: the form is lazy, so a query on what
    /// it holds stops matching once that is scrolled away.
    @MainActor
    private func scrollSettings(_ app: XCUIApplication, to element: XCUIElement) {
        let x = isPad ? 0.7 : 0.5
        XCTAssertTrue(scrollUntil(drag: {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
        }) { element.exists && element.isHittable && element.frame.maxY < app.frame.maxY - 20 },
                      "\(element) never scrolled into view in Settings")
    }
}
