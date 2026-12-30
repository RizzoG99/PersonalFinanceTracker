//
//  AppStoreScreenshotTests.swift
//  PersonalFinanceTrakerUITests
//
//  Captures the raw App Store screenshots. Driven by `scripts/app-store-screenshots`, which
//  sets the output folder and the language, then adds the captions.
//

import XCTest

final class AppStoreScreenshotTests: XCTestCase {
    private var output: URL!
    private var isItalian = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["APP_STORE_SHOTS_DIR"], !path.isEmpty else {
            throw XCTSkip("Run via scripts/app-store-screenshots")
        }
        isItalian = environment["APP_STORE_SHOTS_LANG"] == "it"
        output = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    private func label(_ italian: String, _ english: String) -> String { isItalian ? italian : english }

    @MainActor
    func testCapture() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skipOnboarding", "-hideTips", "-seedAppStoreScreenshots",
            // No "new" dot on the gear.
            "-feature_discovery_last_seen_release_id", "1.0-highlights-2026-09",
            "-AppleLanguages", isItalian ? "(it)" : "(en)",
            "-AppleLocale", isItalian ? "it_IT" : "en_IE",
        ]
        // The app runs in a zone where it is now nine-something, so the greeting fits the 9:41 clock.
        let hour = Calendar(identifier: .gregorian).dateComponents(in: .gmt, from: .now).hour!
        let offset = hour <= 21 ? 9 - hour : 33 - hour
        app.launchEnvironment["TZ"] = offset > 0 ? "Etc/GMT-\(offset)" : "Etc/GMT+\(-offset)"
        app.launch()

        if UIDevice.current.userInterfaceIdiom == .pad {
            // By a row it holds: the system translates the "Sidebar" name.
            let sidebar = app.collectionViews
                .containing(NSPredicate(format: "label BEGINSWITH %@", label("Obiettivi", "Goals"))).firstMatch
            XCTAssertTrue(sidebar.waitForExistence(timeout: 30))
            try shoot("home")
            for (name, title) in [
                ("insights", label("Analisi", "Insights")), ("recurring", label("Ricorrenti", "Recurring")),
                ("goals", label("Obiettivi", "Goals")), ("budgets", "Budget"), ("activity", label("Attività", "Activity")),
            ] {
                // "Analisi" and "Insights" also head a sidebar group: the row comes last.
                let matches = sidebar.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", title))
                tap(matches.element(boundBy: matches.count - 1))
                try shoot(name)
            }
            return
        }

        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 30))
        try shoot("home")

        tap(tabs.buttons[label("Attività", "Activity")])
        try shoot("activity")
        let trip = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", label("Weekend a Lisbona", "Lisbon weekend"))
        ).firstMatch
        for _ in 0..<5 where !(trip.exists && trip.isHittable) { app.swipeUp(velocity: .slow) }
        tap(trip)
        try shoot("trip")
        tap(app.buttons[label("Fine", "Done")].firstMatch)

        tap(tabs.buttons[label("Pianifica", "Plan")])
        try shoot("plan")
        app.swipeUp(velocity: .slow)
        try shoot("goals")

        tap(tabs.buttons[label("Analisi", "Insights")])
        try shoot("insights")

        tap(tabs.buttons["Home"])
        tap(app.buttons[label("Aggiungi transazione", "Add transaction")].firstMatch)
        tap(app.textFields.firstMatch)
        app.typeText(isItalian ? "24,50" : "24.50")
        tap(app.buttons[label("Fine", "Done")].firstMatch)
        tap(app.textFields.element(boundBy: 1))
        app.typeText(label("Pranzo fuori", "Lunch out"))
        tap(app.buttons[label("Fine", "Done")].firstMatch)
        tap(app.buttons[label("Ristoranti", "Restaurants")].firstMatch)
        try shoot("add")
    }

    @MainActor
    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)")
        element.tap()
    }

    /// Charts and sheets animate in; wait them out so nothing is caught mid-flight.
    @MainActor
    private func shoot(_ name: String) throws {
        if name == "insights" {
            // Its data loads after the screen appears: the recap card means it's there.
            let recap = XCUIApplication().descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", label("nel dettaglio", "in detail"))
            ).firstMatch
            XCTAssertTrue(recap.waitForExistence(timeout: 30), "Insights still empty")
        }
        Thread.sleep(forTimeInterval: 2.5)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: output.appending(path: "\(name).png"))
    }
}
