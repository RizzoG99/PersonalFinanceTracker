import XCTest

final class PrivacyPolicyScenarioTests: ScenarioTestCase {
    @MainActor
    func testPrivacyPolicyIsReachableInSettings() throws {
        let app = launchApp()
        let settings = UIDevice.current.userInterfaceIdiom == .pad
            ? app.collectionViews["Sidebar"].staticTexts["Settings"].firstMatch
            : app.buttons["Open profile"]
        XCTAssertTrue(settings.waitForExistence(timeout: 30))
        settings.tap()

        let form = app.collectionViews.containing(.segmentedControl, identifier: nil).firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 10))
        let policy = form.descendants(matching: .any)["settings.privacyPolicy"].firstMatch
        for _ in 0..<20 {
            if policy.exists && policy.isHittable { break }
            form.swipeUp(velocity: .slow)
        }

        XCTAssertTrue(policy.exists && policy.isHittable, "The privacy policy should be reachable in Settings")
        XCTAssertEqual(policy.label, "Privacy Policy")
        shoot(app, "PrivacyPolicy")
    }
}
