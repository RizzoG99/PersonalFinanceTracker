import SwiftUI

/// Settings entry for the opening balance (#197). Shows the anchor, not the live balance —
/// Profile doesn't load transactions; Home does.
struct ProfileBalanceSection: View {
    @Environment(AppSettings.self) private var appSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Observed, so picking another currency in the section above redraws the row.
    @AppStorage("app_base_currency") private var currencyCode = "EUR"
    @Binding var selectedDetent: PresentationDetent
    @Binding var route: ProfileRoute?

    var body: some View {
        // Side by side; stacked at accessibility sizes, so the amount stays whole.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 8) {
            Text("BALANCE")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.textDim)
                .padding(.horizontal, 4)
            Button {
                selectedDetent = .large // room for the form above the keyboard
                route = .openingBalance
            } label: {
                HStack {
                    layout {
                        Text("Opening balance")
                            .foregroundStyle(.textPrimary)
                        if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                        value
                            .foregroundStyle(.textMid)
                    }
                    if dynamicTypeSize.isAccessibilitySize { Spacer() }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.textDim)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openingBalanceRow")
        }
    }

    @ViewBuilder
    private var value: some View {
        if let opening = appSettings.openingBalance {
            let amount = appSettings.hideAmounts
                ? "••••"
                : opening.amountInBase(CurrencyService()).formattedEUR(currency: currencyCode)
            Text(verbatim: "\(amount) · \(opening.day.formatted(.dateTime.day().month(.abbreviated)))")
                .monospacedDigit()
                .privacyBlur()
        } else {
            Text("Not set")
        }
    }
}
