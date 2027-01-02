//
//  AccountBalanceCardView.swift
//  PersonalFinanceTraker
//

import SwiftUI
import SwiftData

/// Home's real balance (#197): the opening balance plus everything recorded since.
/// Independent from Safe to Spend; tapping it re-anchors to today's bank figure.
struct AccountBalanceCardView: View {
    @Environment(DashboardViewModel.self) private var viewModel
    @Environment(AppSettings.self) private var appSettings
    /// Observed, so changing the currency in Settings redraws the card.
    @AppStorage("app_base_currency") private var currencyCode = "EUR"
    @State private var showingEditor = false

    var body: some View {
        Group {
            if let opening = appSettings.openingBalance {
                balanceCard(opening)
            } else if !viewModel.hasNoTransactions {
                // An empty Home already asks for a first transaction; one prompt at a time.
                setPrompt
            }
        }
        .accessibilityIdentifier("accountBalanceCard")
        .sheet(isPresented: $showingEditor) {
            NavigationStack { OpeningBalanceSheet() }
                .presentationBackground { AppBackground() }
        }
    }

    /// nil until Home's first successful load: never show the bare opening amount as if it
    /// were the balance. A later failed reload keeps the last good transactions, like Safe to Spend.
    private func currentBalance(_ opening: OpeningBalance) -> Decimal? {
        guard viewModel.safeToSpend != nil else { return nil }
        // ponytail: O(n) over loaded snapshots per render; move into DashboardViewModel.calculateMetrics if it shows in a profile
        return opening.balance(transactions: viewModel.transactions, currencyService: CurrencyService(), now: viewModel.currentDate())
    }

    private func balanceCard(_ opening: OpeningBalance) -> some View {
        let balance = currentBalance(opening)
        let since = opening.day.formatted(.dateTime.day().month(.abbreviated))
        let start = appSettings.hideAmounts ? "••••" : opening.amountInBase(CurrencyService()).formattedEUR(currency: currencyCode)
        return Button { showingEditor = true } label: {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Balance")
                            .font(.subheadline)
                            .foregroundStyle(.textMid)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.textDim)
                            .accessibilityHidden(true)
                    }
                    if let balance {
                        // Fixed-width mask when hidden, like Safe to Spend: glyph width would leak magnitude.
                        Text(verbatim: appSettings.hideAmounts ? "••••••" : balance.formattedEUR(currency: currencyCode))
                            .font(.title2.bold())
                            .foregroundStyle(balance < 0 ? Color.negative : Color.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .monospacedDigit()
                            .privacyBlur(radius: 8)
                    } else {
                        Text(verbatim: "€0,000.00")
                            .font(.title2.bold())
                            .redacted(reason: .placeholder)
                    }
                    Text("Since \(since) · started at \(start)")
                        .font(.subheadline)
                        .foregroundStyle(.textMid)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacyBlur()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // .plain only hit-tests drawn pixels; without this gaps between texts ignore taps.
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the balance editor")
    }

    private var setPrompt: some View {
        Button { showingEditor = true } label: {
            GlassCard {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("How much is in your account?")
                            .font(.subheadline)
                            .foregroundStyle(.textPrimary)
                        Text("Set your balance")
                            .font(.subheadline.bold())
                            .foregroundStyle(.accentIndigo)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.textDim)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the balance editor")
    }
}

#Preview {
    let schema = Schema([TransactionModel.self, CategoryModel.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [config])
    SampleData.populateModelContext(container.mainContext)
    let repo = TransactionActor.make(container)
    let dashVM = DashboardViewModel(repo: repo)
    dashVM.load()
    let settings = AppSettings()
    settings.openingBalance = OpeningBalance(amount: 1_500, currencyCode: "EUR", asOf: .now.addingTimeInterval(-10 * 86_400))
    return AccountBalanceCardView()
        .padding(16)
        .environment(dashVM)
        .environment(settings)
        .modelContainer(container)
}
