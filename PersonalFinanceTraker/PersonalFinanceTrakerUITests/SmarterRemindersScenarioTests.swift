//
//  SmarterRemindersScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #494: the daily reminder reflects the real iOS permission, and missed days can be caught up
//  in the app. `-fakeNotificationPermission denied` stands in for notifications turned off in
//  iOS Settings (the simulator's real permission can't be set from XCUITest), and
//  `-reminderEnabled YES` for the Profile toggle being on. `-seedCatchUpDays` logs the last week
//  except 2 and 6 days ago.
//
//  Not scenarios, by nature: S4 (an App Intent cancels today's reminder) and S5 (the schedule
//  after 14 days away) happen outside the UI. `ReminderSchedulerTests`
//  cover them. S2's "on later launches" is a unit-level fact too: `-skipOnboarding` wipes the
//  settings at every launch, so a relaunch can't show it.
//

import XCTest

final class SmarterRemindersScenarioTests: ScenarioTestCase {
    private let denied = ["-fakeNotificationPermission", "denied", "-reminderEnabled", "YES"]
    private let bannerText = NSPredicate(format: "label BEGINSWITH 'Notifications are off in iOS Settings'")

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    // MARK: - S1–S3: the real permission

    /// S1: reminder on, iOS says no — Home explains with a way to Settings, Profile marks the row.
    @MainActor
    func testS1_homeAndProfileSayNotificationsAreOff() throws {
        let app = launchApp(denied)
        let banner = revealOnHome(app, app.staticTexts.matching(bannerText).firstMatch)
        XCTAssertTrue(app.buttons["Open Settings"].firstMatch.exists, "no Open Settings button in the banner")
        shoot(app, "S1")
        try auditAccessibility(app, "S1", screens: "Home")
        XCTAssertTrue(banner.exists)

        openSettings(app)
        let off = app.staticTexts["Off in iOS Settings"]
        scrollSettings(app, until: off)
        XCTAssertTrue(app.buttons["Open Settings"].firstMatch.exists, "no Open Settings button in Profile")
    }

    /// S2: dismissing the banner removes it. Staying away on later launches is covered by unit
    /// tests (see the header); here the dismissal must survive leaving and returning to the app.
    @MainActor
    func testS2_dismissedBannerStaysGone() throws {
        try skipInDark()
        let app = launchApp(denied)
        revealOnHome(app, app.staticTexts.matching(bannerText).firstMatch)
        let dismiss = app.buttons["Dismiss notifications banner"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5), "no dismiss button on the banner")
        dismiss.tap()
        XCTAssertTrue(app.staticTexts.matching(bannerText).firstMatch.waitForNonExistence(timeout: 5), "the banner stayed")

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.scrollViews["homeDashboard"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts.matching(bannerText).firstMatch.waitForExistence(timeout: 2), "the banner came back")
        shoot(app, "S2")
    }

    /// S3: turning the toggle on while denied explains and links to Settings; it is not switched back off.
    @MainActor
    func testS3_deniedToggleExplainsInsteadOfResetting() throws {
        let app = launchApp(["-fakeNotificationPermission", "denied"])
        openSettings(app)
        let toggle = app.switches["Daily Reminder"]
        scrollSettings(app, until: toggle)
        XCTAssertEqual(toggle.value as? String, "0", "the reminder should start off")
        // The switch itself: a tap in the middle of the row lands on the label and does nothing.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()

        let alert = app.alerts["Notifications are off"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "no explanation after turning the reminder on")
        XCTAssertTrue(alert.buttons["Open Settings"].exists, "the explanation doesn't link to Settings")
        shoot(app, "S3")
        alert.buttons["Not Now"].tap()

        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1", "the toggle was silently switched off")
        XCTAssertTrue(app.staticTexts["Off in iOS Settings"].waitForExistence(timeout: 5), "the row doesn't say why")
        try auditAccessibility(app, "S3", screens: "Settings")
    }

    // MARK: - S6–S8: catch-up

    /// S6: of the last 7 days exactly the two without a transaction are listed, each with both actions.
    @MainActor
    func testS6_catchUpListsExactlyTheMissedDays() throws {
        let app = launchApp(["-seedCatchUpDays"])
        let first = revealOnHome(app, app.buttons.matching(identifier: "catchUpNoSpend").firstMatch)
        XCTAssertEqual(app.buttons.matching(identifier: "catchUpNoSpend").count, 2)
        XCTAssertEqual(app.buttons.matching(identifier: "catchUpAdd").count, 2)
        // Newest first: 2 days ago, then 6.
        let labels = app.buttons.matching(identifier: "catchUpNoSpend").allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(labels[0].contains(weekday(daysAgo: 2)), "first row isn't 2 days ago: \(labels)")
        XCTAssertTrue(labels[1].contains(weekday(daysAgo: 6)), "second row isn't 6 days ago: \(labels)")
        shoot(app, "S6")
        try auditAccessibility(app, "S6", screens: "Home")
        XCTAssertTrue(first.exists)
    }

    /// S7: "No spending" takes the day off the list and counts toward the streak; "Add" opens
    /// the form dated to the other day.
    @MainActor
    func testS7_noSpendingCountsAndAddOpensTheDay() throws {
        try skipInDark()
        let app = launchApp(["-seedCatchUpDays"])
        let noSpending = revealOnHome(app, app.buttons.matching(identifier: "catchUpNoSpend").firstMatch)
        noSpending.tap()
        XCTAssertTrue(
            app.buttons.matching(identifier: "catchUpNoSpend").element(boundBy: 1).waitForNonExistence(timeout: 5),
            "the day stayed on the list"
        )
        XCTAssertEqual(app.buttons.matching(identifier: "catchUpNoSpend").count, 1)

        // Streak: today (checked in now), yesterday, the caught-up day and the three logged
        // before it make 6; without the catch-up it would be 2.
        let confirm = revealOnHome(app, app.buttons["Confirm no spending"])
        confirm.tap()
        XCTAssertTrue(
            app.staticTexts["6 days in a row"].waitForExistence(timeout: 10),
            "the caught-up day didn't extend the streak"
        )
        shoot(app, "S7")

        let add = revealOnHome(app, app.buttons.matching(identifier: "catchUpAdd").firstMatch)
        add.tap()
        // The form's Date row shows "14 Dec 2026" (a date picker on iPhone, a button on iPad);
        // the catch-up rows say "Monday, 14 Dec", without the year.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IE")
        formatter.dateFormat = "d MMM yyyy"
        let expected = formatter.string(from: Calendar.current.date(byAdding: .day, value: -6, to: .now)!)
        let dated = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", expected, expected)
        ).firstMatch
        // At large text sizes the categories push the Date row off screen, and the form is lazy.
        _ = dated.waitForExistence(timeout: 2)
        XCTAssertTrue(scrollUntil(drag: { dragFormUp(app) }) { dated.exists }, "the add form isn't dated \(expected)")
        shoot(app, "S7-add")
    }

    /// S8: no amount in the catch-up list while Hide amounts is on. (The reminder's own copy has
    /// none either: `ReminderSchedulerTests` checks it.)
    @MainActor
    func testS8_catchUpShowsNoAmountsWhenHidden() throws {
        try skipInDark()
        let app = launchApp(["-seedCatchUpDays"])
        let hide = app.buttons["Hide amounts"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 10), "no Hide amounts button")
        hide.tap()
        revealOnHome(app, app.buttons.matching(identifier: "catchUpNoSpend").firstMatch)
        let amount = NSPredicate(format: "label MATCHES '.*[0-9][.,][0-9]{2}.*' OR label CONTAINS '€'")
        let rowLabels = app.buttons.matching(identifier: "catchUpNoSpend").allElementsBoundByIndex.map(\.label)
            + app.buttons.matching(identifier: "catchUpAdd").allElementsBoundByIndex.map(\.label)
        XCTAssertFalse(rowLabels.contains { amount.evaluate(with: ["label": $0]) }, "an amount in \(rowLabels)")
        shoot(app, "S8")
        XCTAssertFalse(rowLabels.isEmpty, "no catch-up rows to check")
    }

    // MARK: - Helpers

    private func weekday(daysAgo: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IE")
        formatter.dateFormat = "EEEE"
        return formatter.string(from: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!)
    }

    /// Scrolls Home until `element` is on screen and clear of the tab bar.
    @discardableResult
    @MainActor
    private func revealOnHome(_ app: XCUIApplication, _ element: XCUIElement) -> XCUIElement {
        let home = app.scrollViews["homeDashboard"]
        XCTAssertTrue(home.waitForExistence(timeout: 30), "Home never appeared")
        let bottomLimit = isPad ? CGFloat.infinity : app.tabBars.firstMatch.frame.minY
        func isReady() -> Bool {
            element.exists && element.isHittable && element.frame.midY + 8 < bottomLimit
        }
        _ = element.waitForExistence(timeout: 2)
        XCTAssertTrue(scrollUntil(atMost: 20, drag: {
            // Back up when the element is above the viewport: at large text sizes the first
            // reveal can scroll past what the next step needs.
            if element.exists && element.frame.midY < home.frame.midY - 40 {
                home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
                    .press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)),
                           withVelocity: .slow, thenHoldForDuration: 0.2)
            } else {
                scrollUp(home)
            }
        }, isReady), "\(element) never came clear of the tab bar")
        return element
    }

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
    private func scrollSettings(_ app: XCUIApplication, until element: XCUIElement) {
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
        }, "\(element) never became visible in Settings")
    }
}
