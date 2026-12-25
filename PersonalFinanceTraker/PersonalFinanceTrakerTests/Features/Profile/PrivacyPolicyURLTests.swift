import Foundation
import Testing
@testable import PersonalFinanceTraker

@MainActor
struct PrivacyPolicyURLTests {
    @Test(arguments: [
        ("it_IT", "https://pft.gabrielerizzo.dev/privacy"),
        ("en_IE", "https://pft.gabrielerizzo.dev/privacy/en"),
        ("de_DE", "https://pft.gabrielerizzo.dev/privacy/en"),
    ])
    func opensThePolicyInTheUsersLanguage(locale: String, url: String) {
        #expect(ProfileView.privacyPolicyURL(for: Locale(identifier: locale))?.absoluteString == url)
    }
}
