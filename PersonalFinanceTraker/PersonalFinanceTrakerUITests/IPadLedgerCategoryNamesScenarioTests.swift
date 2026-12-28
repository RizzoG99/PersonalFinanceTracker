//
//  IPadLedgerCategoryNamesScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  The iPad Activity table showed the stored category name, so built-in categories stayed in
//  English with the app in Italian. `-seedMonthCard onTrack` gives rows without a note (the
//  Description column then falls back to the category) and a goal transfer.
//

import XCTest

final class IPadLedgerCategoryNamesScenarioTests: ScenarioTestCase {

    @MainActor
    func testS1_italianShowsAndSortsTranslatedNames() throws {
        let app = try openLedger(language: "it", locale: "it_IT", activity: "Attività")
        for name in ["Spesa", "Affitto/Mutuo", "Ristoranti"] {
            // Twice per row: the Category column, and Description standing in for the empty note.
            XCTAssertTrue(cells(app, name).firstMatch.waitForExistence(timeout: 10), "'\(name)' is not in the table")
            XCTAssertGreaterThanOrEqual(cells(app, name).count, 2, "'\(name)' is missing from a column")
        }
        for name in ["Groceries", "Rent/Mortgage", "Restaurants"] {
            XCTAssertFalse(cells(app, name).firstMatch.exists, "'\(name)' is still in English")
        }
        XCTAssertTrue(cells(app, "→ Emergency fund").firstMatch.exists, "the goal transfer's name changed")
        shoot(app, "S1")

        // The filter chip above the table has the same label: the column header is the lower one.
        let headers = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Categoria'")).allElementsBoundByIndex
        try XCTUnwrap(headers.max { $0.frame.minY < $1.frame.minY }).tap()
        // By the stored names, Gas and Groceries come before Rent/Mortgage.
        let rent = cells(app, "Affitto/Mutuo").firstMatch
        let gas = cells(app, "Benzina").firstMatch
        let sorted = NSPredicate { _, _ in rent.exists && gas.exists && rent.frame.minY < gas.frame.minY }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: sorted, object: nil)], timeout: 10), .completed,
                       "the Category column is not in Italian alphabetical order")
        shoot(app, "S1-sorted")
    }

    @MainActor
    func testS2_englishIsUnchanged() throws {
        let app = try openLedger(language: "en", locale: "en_IE", activity: "Activity")
        for name in ["Groceries", "Rent/Mortgage", "Restaurants", "→ Emergency fund"] {
            XCTAssertTrue(cells(app, name).firstMatch.waitForExistence(timeout: 10), "'\(name)' is not in the table")
        }
        shoot(app, "S2")
    }

    // MARK: - Steps

    @MainActor
    private func openLedger(language: String, locale: String, activity: String) throws -> XCUIApplication {
        try skipInDark()
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only: iPhone has no table")
        let app = XCUIApplication()
        app.launchArguments = [
            "-skipOnboarding", "-seedSampleData", "-seedMonthCard", "onTrack", "-hideTips",
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
        ]
        app.launch()
        let row = app.staticTexts[activity].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "no '\(activity)' in the sidebar")
        row.tap()
        XCTAssertTrue(app.navigationBars[activity].waitForExistence(timeout: 10), "Activity did not open")
        return app
    }

    @MainActor
    private func cells(_ app: XCUIApplication, _ name: String) -> XCUIElementQuery {
        app.staticTexts.matching(NSPredicate(format: "label == %@", name))
    }
}
