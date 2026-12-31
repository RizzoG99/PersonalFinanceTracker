//
//  LayoutFixesScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  Controls and messages that sat in the wrong place: #522 (S1, S2), #524 (S3, S8), #514 (S4),
//  #159 (S5) and #256 (S6, S7). S1–S3 are about a folded iPhone Duo, which `scripts/xcb
//  scenarios` doesn't run by default: point PFT_SIM_UDID at one. On any other iPhone they
//  check that nothing moved.
//

import XCTest

final class LayoutFixesScenarioTests: TravelScenarioSteps {

    @MainActor
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// #522 — in landscape, + opens the form in one tap on every tab.
    @MainActor
    func testS1_addStaysInTheBarInLandscape() throws {
        try skipInDark()
        try XCTSkipIf(isPad, "Per-screen toolbar items are iPhone-only")
        let app = launchApp()
        XCUIDevice.shared.orientation = .landscapeLeft
        for tab in ["Home", "Activity", "Plan", "Insights"] {
            openTab(app, tab)
            let add = app.buttons.matching(label("Add transaction")).firstMatch
            let inBar = add.waitForExistence(timeout: 5) && add.isHittable
            shoot(app, "S1-\(tab)")
            XCTAssertTrue(inBar, "\(tab): + is not directly visible")
            add.tap()
            XCTAssertTrue(amountField(app).waitForExistence(timeout: 10), "\(tab): + did not open the form")
            hittable(app.buttons.matching(label("Cancel"))).tap()
            XCTAssertTrue(amountField(app).waitForNonExistence(timeout: 10), "\(tab): the form stayed open")
        }
    }

    /// #522 — Settings can be reached from Activity in landscape, from the bar or its overflow menu.
    @MainActor
    func testS2_settingsReachableFromActivityInLandscape() throws {
        try skipInDark()
        try XCTSkipIf(isPad, "Per-screen toolbar items are iPhone-only")
        let app = launchApp()
        XCUIDevice.shared.orientation = .landscapeLeft
        openTab(app, "Activity")
        // The menu reads the button's title, "Settings"; the bar its VoiceOver label.
        let settings = app.buttons.matching(NSPredicate(format: "label IN {'Open profile', 'Settings'}")).firstMatch
        if !(settings.waitForExistence(timeout: 5) && settings.isHittable) {
            hittable(app.buttons.matching(label("More"))).tap()
            _ = settings.waitForExistence(timeout: 5)
        }
        shoot(app, "S2")
        XCTAssertTrue(settings.exists && settings.isHittable, "Settings is neither in the bar nor in the menu")
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Settings did not open")
    }

    /// #524 — the Undo banner sits just above the tab bar, or just above the bottom edge without one.
    @MainActor
    func testS3_undoBannerSitsAtTheBottom() throws {
        try skipInDark()
        try XCTSkipIf(isPad, "MainTabView is the iPhone shell")
        let app = launchApp()
        openTab(app, "Activity")
        let row = app.buttons.matching(label(containing: "Morning coffee")).firstMatch
        _ = row.waitForExistence(timeout: 10)
        let window = app.windows.firstMatch.frame
        let bar = app.tabBars.firstMatch
        let floor = bar.exists && bar.frame.minY > window.midY ? bar.frame.minY : window.maxY
        // Clear of the tab bar, not only hittable: at large text sizes the row starts under it,
        // and the swipe would change tab.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        XCTAssertTrue(scrollUntil(atMost: 15, drag: {
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }) { row.exists && row.isHittable && row.frame.midY < floor - 40 }, "the row never got clear of the tab bar")
        let undo = app.buttons.matching(label("Undo delete")).firstMatch
        // Undo first, picture after: the banner leaves by itself within a few seconds.
        delete(row, app, until: undo)
        XCTAssertTrue(row.waitForNonExistence(timeout: 2), "the row is still listed")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5), "the banner stayed")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Undo did not bring the row back")

        delete(row, app, until: undo)
        // The lower of the two: at large text sizes the message is far taller than the button beside it.
        let message = app.staticTexts.matching(label(containing: "transaction deleted")).firstMatch
        let bannerBottom = max(undo.frame.maxY, message.exists ? message.frame.maxY : 0)
        shoot(app, "S3")
        XCTAssertLessThanOrEqual(bannerBottom, floor, "the banner is over the tab bar or off screen")
        XCTAssertLessThan(floor - bannerBottom, 70, "the banner floats above the bottom")
    }

    /// #514 — a search that finds nothing leaves the filter chips clear, and its message can be read.
    @MainActor
    func testS4_noResultsStartsBelowTheChips() throws {
        try skipInDark()
        let app = launchApp()
        if isPad { openActivity(app) } else { openTab(app, "Activity") }
        let search = app.searchFields.firstMatch
        // iPhone hides the field until the list is pulled down.
        if !search.waitForExistence(timeout: 3) { app.swipeDown() }
        focus(search)
        search.typeText("zzzz")
        let title = app.staticTexts.matching(label(beginningWith: "No Results")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "no empty-search message")
        shoot(app, "S4")
        let chip = app.buttons.matching(label("Amount")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "the filter chips are gone")
        XCTAssertGreaterThanOrEqual(title.frame.minY, chip.frame.maxY, "the message covers the filter chips")

        let hint = app.staticTexts.matching(label(beginningWith: "Check the spelling")).firstMatch
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(isPad || keyboard.exists, "the keyboard is closed: nothing to scroll clear of")
        let bar = app.navigationBars.firstMatch
        let ceiling = bar.exists ? bar.frame.maxY : 0
        let bottom = keyboard.exists ? keyboard.frame.minY : app.windows.firstMatch.frame.maxY
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        let readable = scrollUntil(atMost: 8, drag: {
            middle.press(forDuration: 0.05, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.2)
        }) { hint.exists && hint.frame.maxY <= bottom && hint.frame.maxY > ceiling + 20 }
        shoot(app, "S4-end")
        XCTAssertTrue(readable, "the end of the message can't be reached")
    }

    /// #159 — iPad: the row of filter chips has the page's background, not a band of its own.
    @MainActor
    func testS5_filterRowMatchesThePage() throws {
        try XCTSkipIf(!isPad, "The band was on the iPad ledger only")
        let app = launchApp()
        openActivity(app)
        let chip = app.buttons.matching(label("Amount")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "no filter chips")
        let strip = app.scrollViews.containing(label("Amount")).firstMatch.frame
        shoot(app, "S5")
        // Both sides of the strip's leading edge, level with the gap above the chips.
        let inside = try pixel(at: CGPoint(x: strip.minX + 2, y: strip.minY + 3))
        let outside = try pixel(at: CGPoint(x: strip.minX - 3, y: strip.minY + 3))
        let step = zip(inside, outside).map { abs($0 - $1) }.max() ?? 0
        XCTAssertLessThanOrEqual(step, 3, "the filter row stands out: \(inside) inside, \(outside) outside")

        scrollUp(app.collectionViews.element(boundBy: app.collectionViews.count - 1))
        shoot(app, "S5-scrolled")
        XCTAssertTrue(chip.isHittable, "the chips did not stay in place")
    }

    /// #256 — the confirmation opens from the "…" button; dismissing it changes nothing.
    @MainActor
    func testS6_deleteTripConfirmationOpensFromItsButton() throws {
        try skipInDark()
        // There the confirmation fills the screen, so its position says nothing.
        try skipInLargeText()
        let app = openNewTrip("Oslo")
        let options = askToDelete(app, "Oslo")
        let confirm = hittable(app.buttons.matching(label("Delete Travel")))
        shoot(app, "S6")
        // How far the red button is from "…", sideways and up or down; 0 where they overlap.
        let across = max(options.minX - confirm.frame.maxX, confirm.frame.minX - options.maxX, 0)
        let down = max(options.minY - confirm.frame.maxY, confirm.frame.minY - options.maxY, 0)
        XCTAssertLessThan(across, 20, "the confirmation is not beside the … button")
        XCTAssertLessThan(down, 320, "the confirmation is far from the … button")

        let cancel = app.buttons.matching(label("Cancel")).allElementsBoundByIndex.first { $0.isHittable }
        // Drawn as a popover, the dialog has no Cancel: a tap outside dismisses it.
        if let cancel { cancel.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap() }
        XCTAssertTrue(app.staticTexts["Delete Oslo?"].waitForNonExistence(timeout: 5), "the confirmation stayed")
        XCTAssertTrue(app.navigationBars["Oslo"].exists, "the trip closed")
    }

    /// #256 — confirming removes the trip and keeps its expenses.
    @MainActor
    func testS7_deletingTheTripKeepsItsExpenses() throws {
        try skipInDark()
        let app = openNewTrip("Bergen")
        hittable(app.buttons.matching(label("Add expense"))).tap()
        addHotelExpense(app)
        openTravels(app)
        openTrip(app, "Bergen")
        _ = askToDelete(app, "Bergen")
        hittable(app.buttons.matching(label("Delete Travel"))).tap()
        XCTAssertTrue(app.navigationBars["Bergen"].waitForNonExistence(timeout: 10), "the trip stayed open")
        XCTAssertTrue(app.staticTexts["No travels yet"].waitForExistence(timeout: 10), "the trip is still listed")
        hittable(app.navigationBars["Travels"].buttons.matching(label("Close"))).tap()
        let expense = app.descendants(matching: .any).matching(label(containing: "Hotel")).firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 10), "the trip's expense is gone")
        shoot(app, "S7")
    }

    /// #524 — starting a selection while the banner is up leaves the selection's buttons free.
    @MainActor
    func testS8_undoBannerClearsTheSelectionBar() throws {
        try skipInDark()
        try skipInLargeText()
        try XCTSkipIf(isPad, "MainTabView is the iPhone shell")
        let app = launchApp()
        openTab(app, "Activity")
        let undo = app.buttons.matching(label("Undo delete")).firstMatch
        let row = app.buttons.matching(label(containing: "Morning coffee")).firstMatch
        let other = app.buttons.matching(label(containing: "Monthly salary")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10) && other.exists, "no transactions")
        delete(row, app, until: undo)
        other.press(forDuration: 0.6)
        let action = app.buttons.matching(label("Description")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 3), "no selection bar")
        XCTAssertTrue(undo.exists, "the banner left too soon to compare")
        let banner = undo.frame, bar = action.frame
        shoot(app, "S8")
        XCTAssertLessThanOrEqual(banner.maxY, bar.minY, "the banner covers the selection bar")
    }

    // MARK: - Steps

    /// iPhone Duo draws the tabs as a side rail, which isn't a tab bar to XCUITest.
    @MainActor
    private func openTab(_ app: XCUIApplication, _ tab: String) {
        let inBar = app.tabBars.buttons[tab]
        let button = inBar.waitForExistence(timeout: 10) ? inBar : app.buttons[tab].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 60), "no \(tab) tab")
        // A tap made while the app still settles after launch can be lost.
        for _ in 0..<3 {
            button.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: button)
            if XCTWaiter().wait(for: [selected], timeout: 3) == .completed { return }
        }
        XCTFail("\(tab) never got selected")
    }

    /// A long swipe deletes at once; a short one shows the button.
    @MainActor
    private func delete(_ row: XCUIElement, _ app: XCUIApplication, until undo: XCUIElement) {
        row.swipeLeft()
        if !undo.waitForExistence(timeout: 2) { hittable(app.buttons.matching(label("Delete"))).tap() }
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo banner")
    }

    /// The detail of a new trip, the only one there is.
    @MainActor
    private func openNewTrip(_ name: String) -> XCUIApplication {
        let app = launchApp()
        openTravels(app)
        deleteAllTravels(app)
        addTravel(app, name)
        openTrip(app, name)
        return app
    }

    /// "…" → Delete Travel, until the confirmation shows; returns the frame of "…".
    @MainActor
    private func askToDelete(_ app: XCUIApplication, _ trip: String) -> CGRect {
        let options = hittable(app.buttons.matching(label("Travel options")))
        let frame = options.frame
        options.tap()
        hittable(app.buttons.matching(label("Delete Travel"))).tap()
        // The whole title: the menu's own item is called "Delete Travel" too.
        XCTAssertTrue(app.staticTexts["Delete \(trip)?"].waitForExistence(timeout: 10), "no confirmation")
        return frame
    }

    /// The screen's colour at a point, as R, G, B from 0 to 255.
    @MainActor
    private func pixel(at point: CGPoint) throws -> [Int] {
        let image = XCUIScreen.main.screenshot().image
        let full = try XCTUnwrap(image.cgImage)
        let scale = CGFloat(full.width) / image.size.width
        let dot = try XCTUnwrap(full.cropping(to: CGRect(x: point.x * scale, y: point.y * scale, width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.draw(dot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return bytes.prefix(3).map(Int.init)
    }
}
