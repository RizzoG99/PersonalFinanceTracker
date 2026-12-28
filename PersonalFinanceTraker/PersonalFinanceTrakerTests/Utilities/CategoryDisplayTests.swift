import Testing
import Foundation
@testable import PersonalFinanceTraker

/// `TransactionSnapshot.categoryDisplay`, the name the iPad Activity table shows and sorts by.
/// The translated cases only run in a localized run: `scripts/xcb test -testLanguage it`.
@Suite struct CategoryDisplayTests {
    private static let isTranslated = "Groceries".localizedCategoryDisplay != "Groceries"

    @Test func customNamesAndGoalTransfersStayAsStored() {
        #expect(TransactionSnapshot.test(amount: -5, category: "Nonna Pina").categoryDisplay == "Nonna Pina")
        #expect(TransactionSnapshot.test(amount: -5, category: "🎸 Band").categoryDisplay == "🎸 Band")
        // A goal named like a built-in category.
        #expect(TransactionSnapshot.test(amount: -5, category: "→ Travel", goalId: UUID()).categoryDisplay == "→ Travel")
    }

    @Test(.enabled(if: isTranslated))
    func builtInNamesAreTranslatedWithAndWithoutEmoji() {
        let shown = "Groceries".localizedCategoryDisplay
        #expect(TransactionSnapshot.test(amount: -5, category: "Groceries").categoryDisplay == shown)
        #expect(TransactionSnapshot.test(amount: -5, category: "🛒 Groceries").categoryDisplay == shown)
    }

    /// Same order as sorting on the shown name directly, both ways, with the next column
    /// breaking ties.
    @Test(arguments: [SortOrder.forward, .reverse])
    @MainActor func tableSortsByTheShownName(direction: SortOrder) {
        let categories = ["Gas", "Rent/Mortgage", "Groceries", "Nonna Pina", "Gas", "Restaurants", "Groceries"]
        let items = categories.enumerated().map { index, category in
            TransactionSnapshot.test(amount: Decimal(-index - 1), category: category)
        }
        let order = [KeyPathComparator(\TransactionSnapshot.categoryDisplay, order: direction), KeyPathComparator(\.amount)]
        #expect(IPadLedgerTable.sorted(items, using: order) == items.sorted(using: order))
    }
}
