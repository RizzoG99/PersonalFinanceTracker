//
//  PrivacyPolicyScenarioTests.swift
//  PersonalFinanceTrakerUITests
//
//  #466: Settings has a Privacy Policy row, and tapping it opens the browser.
//

import XCTest

final class PrivacyPolicyScenarioTests: ScenarioTestCase {
    @MainActor
    func testS1_privacyPolicyOpensFromSettings() throws {
        let app = launchApp()
        let policy = showPolicyRow(app)
        XCTAssertEqual(policy.label, "Privacy Policy")

        // Only that the browser opens: the page itself needs the network.
        policy.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20), "the row did not open the browser")
    }

    /// Apart from S1: the audit scrolls the Form, which can take the row off screen before the tap.
    @MainActor
    func testS2_privacyPolicyRowIsAccessible() throws {
        let app = launchApp()
        _ = showPolicyRow(app)
        shoot(app, "S2")
        try auditAccessibility(app, "S2", screens: "Settings")
    }

    @MainActor
    private func showPolicyRow(_ app: XCUIApplication) -> XCUIElement {
        let settings = UIDevice.current.userInterfaceIdiom == .pad
            ? app.collectionViews["Sidebar"].staticTexts["Settings"].firstMatch
            : app.buttons["Open profile"]
        // 60 s: a pass's first launch after a simulator cold boot can stall (#341).
        XCTAssertTrue(settings.waitForExistence(timeout: 60), "no way into Settings")
        settings.tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10), "Settings did not open")

        let policy = app.descendants(matching: .any)["settings.privacyPolicy"].firstMatch
        XCTAssertTrue(scrollUntil(drag: { scrollUp(app) }) { policy.exists && policy.isHittable },
                      "no Privacy Policy row in Settings")
        return policy
    }
}
