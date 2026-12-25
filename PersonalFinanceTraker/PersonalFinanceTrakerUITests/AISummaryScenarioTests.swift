//
//  AISummaryScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #510: a financial summary to paste into an AI chat, previewed with names the user can hide.
//  `-seedAISummary full` gives six complete pay cycles; `notYet` gives none.
//
//  S14 (nothing after a wipe) is a unit test: with no data the screen has nothing to show.
//
//  Absence checks read the text sections only, because the toggles carry the names too.
//

import XCTest

final class AISummaryScenarioTests: ScenarioTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private let full = ["-seedAISummary", "full"]
    private let sectionIDs = ["request", "summary", "trend", "categories", "planned", "goals"]
    private let question = "Remember these names for next time?"
    private let goalName = "Divorce lawyer"

    // MARK: - Scenarios

    @MainActor
    func testS1_previewShowsSixCyclesWithoutNotes() throws {
        let app = launchApp(full)
        openSummary(app)
        // At AX-XXXL the intro alone fills the screen.
        reveal(app, nameToggle(app, "Mum's care"))
        shoot(app, "S1")
        // A screen name of its own at AX sizes: the findings there name no element (#515).
        let screen = variant.hasSuffix("axxxl") ? "AISummaryAX" : "AISummary"
        try auditAccessibility(app, "S1", screens: screen)

        let trend = text(app, "trend")
        XCTAssertEqual(bullets(trend).count, 6, "not one bullet per cycle:\n\(trend)")
        let summary = text(app, "summary")
        XCTAssertTrue(summary.contains("6 complete"), "the summary doesn't say 6 cycles:\n\(summary)")
        let all = allText(app)
        XCTAssertFalse(all.contains("Anna"), "an expense note is in the text:\n\(all)")
        XCTAssertFalse(all.contains("Mario Rossi"), "a recurring note is in the text:\n\(all)")

        reveal(app, app.buttons["Share"])
        shoot(app, "S1-bottom")
        try auditAccessibility(app, "S1-bottom", screens: screen)
    }

    @MainActor
    func testS2_recurringNoteIsAddedOnRequest() throws {
        let app = launchApp(full)
        openSummary(app)
        let planned = text(app, "planned")
        XCTAssertTrue(
            bullets(planned).contains { $0.contains("Rent/Mortgage") && $0.contains("Monthly") && $0.contains("€800") },
            "no monthly €800 rent in the planned items:\n\(planned)"
        )
        XCTAssertFalse(planned.contains("Mario Rossi"), "the note is shown without being asked for:\n\(planned)")

        flip(app, noteToggle(app, "Rent/Mortgage"), to: "1")
        let withNote = text(app, "planned")
        XCTAssertTrue(withNote.contains("Mario Rossi"), "the note was not added:\n\(withNote)")
        shoot(app, "S2")
    }

    @MainActor
    func testS3_hiddenGoalNameLeavesTheWholeText() throws {
        let app = launchApp(full)
        openSummary(app)
        XCTAssertTrue(text(app, "planned").contains(goalName), "the goal transfer isn't planned by name")
        XCTAssertTrue(text(app, "goals").contains(goalName), "the goal isn't listed by name")

        flip(app, nameToggle(app, goalName), to: "0")
        let all = allText(app)
        XCTAssertFalse(all.contains(goalName), "the hidden name is still in the text:\n\(all)")
        XCTAssertTrue(text(app, "planned").contains("Goal 1"), "no placeholder in the planned items")
        XCTAssertTrue(text(app, "goals").contains("Goal 1"), "no placeholder in the goals")
        shoot(app, "S3")
    }

    @MainActor
    func testS4_namesAreRememberedOnlyOnRequest() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)

        flip(app, nameToggle(app, goalName), to: "0")
        tapButton(app, "Copy")
        answer(app, "Just This Time")
        reopenSummary(app)
        assertValue(app, nameToggle(app, goalName), "1", "the choice was saved after Just This Time")

        flip(app, nameToggle(app, goalName), to: "0")
        tapButton(app, "Copy")
        answer(app, "Remember")
        reopenSummary(app)
        assertValue(app, nameToggle(app, goalName), "0", "the choice was forgotten after Remember")
        let goals = text(app, "goals")
        XCTAssertTrue(goals.contains("Goal 1") && !goals.contains(goalName), "the remembered name is shown:\n\(goals)")
        shoot(app, "S4")
    }

    @MainActor
    func testS5_copyPutsThePreviewOnTheClipboard() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let expected = normalized(allText(app))
        tapButton(app, "Copy")
        assertPastes(app, expected, containing: goalName)
        shoot(app, "S5")
    }

    /// Pastes into Activity's search field (nothing typed there is saved) and compares.
    @MainActor
    private func assertPastes(_ app: XCUIApplication, _ expected: String, containing marker: String) {
        backToSettings(app)
        if isPad {
            app.collectionViews["Sidebar"].staticTexts["Activity"].firstMatch.tap()
        } else {
            app.buttons["Close"].firstMatch.tap()
            let tab = app.tabBars.buttons["Activity"]
            XCTAssertTrue(tab.waitForExistence(timeout: 10), "no Activity tab after closing Settings")
            tab.tap()
        }
        let search = app.searchFields.firstMatch
        // iPhone keeps the field above the list until it is pulled down.
        if !search.waitForExistence(timeout: 3) { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 10), "no search field in Activity")
        search.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the search field didn't take focus")
        let paste = app.menuItems["Paste"].firstMatch
        search.press(forDuration: 1.2)
        if !paste.waitForExistence(timeout: 3) { search.tap() }
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "no Paste in the edit menu")
        paste.tap()

        let arrived = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", marker), object: search
        )
        XCTAssertEqual(XCTWaiter.wait(for: [arrived], timeout: 10), .completed, "the summary wasn't pasted")
        XCTAssertEqual(normalized(search.value as? String ?? ""), expected, "the pasted text differs from the preview")
    }

    @MainActor
    func testS5_finishedShareAsksToRememberNames() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        flip(app, nameToggle(app, goalName), to: "0")
        let expected = normalized(allText(app))
        tapButton(app, "Share")

        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15), "the share sheet didn't open")
        let copy = sheet.descendants(matching: .any).matching(NSPredicate(format: "label == 'Copy'")).firstMatch
        _ = copy.waitForExistence(timeout: 5)
        XCTAssertTrue(scrollUntil(atMost: 6, drag: { sheet.swipeUp() }) { copy.exists && copy.isHittable },
                      "no Copy in the share sheet")
        copy.tap()

        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "the share sheet stayed open")
        XCTAssertTrue(app.staticTexts[question].waitForExistence(timeout: 10), "no remember question after sharing")
        shoot(app, "S5-share")

        // What the share sheet's Copy received, with the name hidden.
        answer(app, "Just This Time")
        assertPastes(app, expected, containing: "Goal 1")
    }

    @MainActor
    func testS6_hiddenAmountsAreMaskedAndCannotLeave() throws {
        let app = launchApp(full)
        let hide = app.buttons["Hide amounts"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 30), "no Hide amounts on Home")
        hide.tap()
        openSummary(app)

        let trend = text(app, "trend")
        XCTAssertTrue(trend.contains("••••"), "amounts aren't masked:\n\(trend)")
        XCTAssertFalse(allText(app).contains("€1,850"), "an amount is readable while hidden")

        for title in ["Share", "Copy"] {
            let button = app.buttons[title]
            scrollIntoView(app, button)
            XCTAssertFalse(button.isEnabled, "\(title) is enabled while amounts are hidden")
        }
        // Scoped to the form: Home's eye button, behind the iPhone sheet, has the same label.
        let show = app.collectionViews.buttons["Show amounts"].firstMatch
        reveal(app, show)
        shoot(app, "S6")
        show.tap()

        for title in ["Share", "Copy"] {
            let button = app.buttons[title]
            scrollIntoView(app, button)
            let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: button)
            XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed, "\(title) stayed disabled")
        }
    }

    @MainActor
    func testS7_noCompleteCycleExplainsInstead() throws {
        let app = launchApp(["-seedAISummary", "notYet"])
        openSummary(app)
        XCTAssertTrue(app.staticTexts["No complete cycle yet"].waitForExistence(timeout: 10), "no explanation")
        XCTAssertFalse(app.buttons["Copy"].waitForExistence(timeout: 2), "Copy with nothing to copy")
        XCTAssertFalse(app.buttons["Share"].exists, "Share with nothing to share")
        shoot(app, "S7")
    }

    @MainActor
    func testS8_rareCategoriesAreGrouped() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let categories = text(app, "categories")
        XCTAssertTrue(categories.contains("Other expenses"), "no grouped line:\n\(categories)")
        shoot(app, "S8")
        let all = allText(app)
        XCTAssertFalse(all.contains("Healthcare"), "a one-off category is named:\n\(all)")
    }

    @MainActor
    func testS9_extraIncomeIsSeparated() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let trend = text(app, "trend")
        XCTAssertTrue(
            bullets(trend).contains { $0.contains("€1,850") && $0.contains("€600") },
            "the bonus isn't apart from the salary:\n\(trend)"
        )
        shoot(app, "S9")
    }

    @MainActor
    func testS10_plannedItemOutsideTheAveragesIsMarked() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let planned = text(app, "planned")
        let insurance = bullets(planned).first { $0.contains("Car Maintenance") }
        XCTAssertNotNil(insurance, "no car insurance bullet:\n\(planned)")
        XCTAssertTrue(insurance?.contains("not included in the averages") == true, "not marked: \(insurance ?? "")")
        shoot(app, "S10")
    }

    @MainActor
    func testS11_balanceIsLeftOutAndSaid() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let hint = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "balance isn't included")).firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 10), "no balance hint on screen")
        shoot(app, "S11")
        let summary = text(app, "summary")
        XCTAssertTrue(summary.contains("balance is not included"), "the text doesn't say it:\n\(summary)")
    }

    @MainActor
    func testS12_hiddenNamesAreAnnouncedInTheRequest() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let before = text(app, "request")
        XCTAssertFalse(before.contains("hidden on purpose"), "announced with nothing hidden:\n\(before)")

        flip(app, nameToggle(app, goalName), to: "0")
        let after = text(app, "request")
        XCTAssertTrue(after.contains("hidden on purpose"), "not announced:\n\(after)")
        shoot(app, "S12")
    }

    @MainActor
    func testS13_foreignCurrencyIsConvertedAndSaid() throws {
        try skipInDark()
        let app = launchApp(full)
        openSummary(app)
        let summary = text(app, "summary")
        XCTAssertTrue(summary.contains("converted from USD"), "the conversion isn't said:\n\(summary)")
        let categories = text(app, "categories")
        // Three payments of $140 over six cycles: €70 if they weren't converted. Not "€600" either.
        XCTAssertTrue(
            bullets(categories).contains {
                $0.contains("Shopping") && $0.range(of: "average €60(?![0-9,])", options: .regularExpression) != nil
            },
            "Shopping doesn't average €60:\n\(categories)"
        )
        shoot(app, "S13")
    }

    // MARK: - Opening the screen

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        if isPad {
            let settings = app.collectionViews["Sidebar"].staticTexts["Settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 30), "no Settings entry in the sidebar")
            settings.tap()
        } else {
            let open = app.buttons["Open profile"]
            XCTAssertTrue(open.waitForExistence(timeout: 30), "no Settings button on Home")
            open.tap()
        }
        XCTAssertTrue(app.segmentedControls.buttons["Auto"].waitForExistence(timeout: 10), "Settings never opened")
    }

    /// Short fixed drags: Settings is a long lazy list, and at AX-XXXL a full swipe flies past the row.
    @MainActor
    private func scrollSettings(_ app: XCUIApplication, until element: XCUIElement, _ message: String) {
        let list = app.collectionViews.containing(.segmentedControl, identifier: nil).firstMatch
        let frame = list.waitForExistence(timeout: 5) ? list.frame : app.windows.firstMatch.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + frame.height * 0.75))
        let end = origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + frame.height * 0.25))
        XCTAssertTrue(scrollUntil(drag: {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }) {
            // Clear of the bottom edge too: a row half under it is hittable but a tap can miss.
            element.exists && element.isHittable
                && element.frame.maxY < app.windows.firstMatch.frame.maxY - 120
        }, message)
    }

    @MainActor
    private func openSummary(_ app: XCUIApplication) {
        openSettings(app)
        openSummaryRow(app)
    }

    @MainActor
    private func openSummaryRow(_ app: XCUIApplication) {
        let row = app.buttons["Summary for AI"]
        scrollSettings(app, until: row, "no Summary for AI row in Settings")
        row.tap()
        XCTAssertTrue(app.navigationBars["Summary for AI"].waitForExistence(timeout: 10), "the summary didn't open")
    }

    @MainActor
    private func backToSettings(_ app: XCUIApplication) {
        let back = app.navigationBars["Summary for AI"].buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no back button")
        back.tap()
        XCTAssertTrue(app.navigationBars["Summary for AI"].waitForNonExistence(timeout: 10), "the summary stayed open")
    }

    /// Leaves and returns within one launch: `-skipOnboarding` clears preferences at launch.
    @MainActor
    private func reopenSummary(_ app: XCUIApplication) {
        backToSettings(app)
        openSummaryRow(app)
    }

    // MARK: - On the screen

    /// Drags the form until `isReady`, first toward where `element` is, then the other way.
    /// Downward first when it isn't in the tree: a drag down at the top would close the iPhone sheet.
    @MainActor
    private func scrollForm(_ app: XCUIApplication, to element: XCUIElement, _ isReady: () -> Bool) -> Bool {
        if isReady() { return true }
        _ = element.waitForExistence(timeout: 2)
        if isReady() { return true }
        let window = app.windows.firstMatch.frame
        // The bar's column, so the drag stays in the detail beside the iPad sidebar.
        let x = app.navigationBars["Summary for AI"].frame.midX
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func drag(from start: CGFloat, to end: CGFloat, _ velocity: XCUIGestureVelocity) {
            origin.withOffset(CGVector(dx: x, dy: window.height * start))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: window.height * end)),
                       withVelocity: velocity, thenHoldForDuration: 0.2)
        }
        // Long, fast drags until the element is in the tree: at AX-XXXL the form is over a dozen
        // screens and a test has 10 minutes. They overshoot, so then short, slow ones toward it.
        func scroll(up: Bool) -> () -> Void {
            {
                if element.exists {
                    let isAbove = element.frame.midY < window.midY
                    drag(from: isAbove ? 0.35 : 0.65, to: isAbove ? 0.65 : 0.35, .slow)
                } else {
                    drag(from: up ? 0.22 : 0.85, to: up ? 0.85 : 0.22, .fast)
                }
            }
        }
        let isAbove = element.exists && element.frame.midY < window.midY
        let first = scroll(up: isAbove)
        let second = scroll(up: !isAbove)
        return scrollUntil(atMost: 60, drag: first, isReady) || scrollUntil(atMost: 60, drag: second, isReady)
    }

    /// Between the navigation bar and the bottom edge, whether or not it is enabled.
    @MainActor
    private func isInView(_ app: XCUIApplication, _ element: XCUIElement) -> Bool {
        element.exists
            && element.frame.midY > app.navigationBars["Summary for AI"].frame.maxY
            && element.frame.midY < app.windows.firstMatch.frame.maxY - 60
    }

    @MainActor
    private func scrollIntoView(_ app: XCUIApplication, _ element: XCUIElement) {
        XCTAssertTrue(scrollForm(app, to: element) { isInView(app, element) }, "\(element) never came into view")
    }

    /// In view and tappable.
    @MainActor
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement) {
        XCTAssertTrue(scrollForm(app, to: element) { isInView(app, element) && element.isHittable },
                      "\(element) never became tappable")
    }

    @MainActor
    private func tapButton(_ app: XCUIApplication, _ title: String) {
        let button = app.buttons[title]
        reveal(app, button)
        button.tap()
    }

    @MainActor
    private func answer(_ app: XCUIApplication, _ title: String) {
        XCTAssertTrue(app.staticTexts[question].waitForExistence(timeout: 10), "no remember question")
        let button = app.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(title) in the question")
        button.tap()
        XCTAssertTrue(app.staticTexts[question].waitForNonExistence(timeout: 5), "the question stayed")
    }

    // MARK: - Toggles

    private func nameToggle(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        toggle(app, "aiSummaryName-", name)
    }

    private func noteToggle(_ app: XCUIApplication, _ item: String) -> XCUIElement {
        toggle(app, "aiSummaryNote-", item)
    }

    private func toggle(_ app: XCUIApplication, _ prefix: String, _ label: String) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", prefix, label)).firstMatch
    }

    @MainActor
    private func flip(_ app: XCUIApplication, _ toggle: XCUIElement, to value: String) {
        reveal(app, toggle)
        XCTAssertNotEqual(toggle.value as? String, value, "\(toggle) is already \(value)")
        // The switch itself: a tap in the middle of the row lands on the label and does nothing.
        let control = toggle.switches.firstMatch
        if control.exists {
            control.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        assertValue(app, toggle, value, "\(toggle) didn't change")
    }

    @MainActor
    private func assertValue(_ app: XCUIApplication, _ toggle: XCUIElement, _ value: String, _ message: String) {
        reveal(app, toggle)
        let reached = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [reached], timeout: 5), .completed, message)
    }

    // MARK: - Text

    /// One text section's text. The form is lazy, so it is scrolled to first.
    @MainActor
    private func text(_ app: XCUIApplication, _ id: String) -> String {
        let section = app.descendants(matching: .any).matching(identifier: "aiSummary-\(id)").firstMatch
        XCTAssertTrue(scrollForm(app, to: section) { section.exists }, "no \(id) section")
        return section.label
    }

    /// Every section, joined as the copied text is.
    @MainActor
    private func allText(_ app: XCUIApplication) -> String {
        sectionIDs.map { text(app, $0) }.joined(separator: "\n\n")
    }

    private func bullets(_ text: String) -> [String] {
        text.split(separator: "\n").map(String.init).filter { $0.hasPrefix("- ") }
    }

    /// The search field is a single line, so only the words can be compared.
    private func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
