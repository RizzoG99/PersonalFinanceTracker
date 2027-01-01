# Hygiene

- If the project requires secrets such as API keys, never include them in the repository.
- Code comments and documentation comments should be present where the logic isn't self-evident.
- Unit tests should exist for core application logic. UI tests only where unit tests are not possible.
- `@AppStorage` must never be used to store usernames, passwords, or other sensitive data. Use the keychain for that.
- If SwiftLint is configured, it should return no warnings or errors.
- Add user-facing strings the way the app already does: literal keys such as `Text("Category")` or `String(localized: "Category")`, with entries in the string catalog. Offer to translate new keys into all languages supported by the project.
- Build and test with `scripts/xcb`. If the Xcode MCP is configured, use it only for what the script cannot do: `RenderPreview` captures images of rendered SwiftUI previews, and `DocumentationSearch` searches Apple’s documentation.
