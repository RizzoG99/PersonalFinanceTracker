import Testing
@testable import PersonalFinanceTraker

@MainActor
struct CurrencyAmountFieldTests {
    /// The field draws the symbol beside the text, so the text must not carry it too (#502).
    @Test func displayTextHasNoCurrencySymbol() {
        let text = CurrencyAmountField.displayString(1234.5)

        #expect(text.filter(\.isNumber) == "123450")
        #expect(text.allSatisfy { $0.isNumber || $0 == "." || $0 == "," || $0.isWhitespace })
    }
}
