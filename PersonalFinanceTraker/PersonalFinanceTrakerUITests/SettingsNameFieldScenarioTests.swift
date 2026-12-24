//
//  SettingsNameFieldScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #353: the name field at the top of Settings says what it is for, and the accessibility
//  audit reports nothing for it.
//

import XCTest

final class SettingsNameFieldScenarioTests: ScenarioTestCase {

    @MainActor
    func testS1_nameFieldIsAnnouncedAndNotClipped() throws {
        let app = launchApp()
        if UIDevice.current.userInterfaceIdiom == .pad {
            let settings = app.collectionViews["Sidebar"].staticTexts["Settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 30), "no Settings entry in the sidebar")
            settings.tap()
        } else {
            let open = app.buttons["Open profile"]
            // 60 s: a pass's first launch after a simulator cold boot can stall (#341).
            XCTAssertTrue(open.waitForExistence(timeout: 60), "no Settings button on Home")
            open.tap()
        }
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "no text field announced as Name")
        XCTAssertEqual(name.value as? String, "Alex")
        shoot(app, "S1")
        try auditAccessibility(app, "S1", screens: "Settings")
    }
}
