//
//  OpeningBalanceSheet.swift
//  PersonalFinanceTraker
//

import SwiftUI

/// Sets, updates or removes the opening balance (#197). Pushed from Settings, presented
/// in its own NavigationStack from Home.
///
/// Updating starts from an empty field with the amount entered before as its placeholder: saving
/// without typing keeps the balance, and a new amount starts it again as of today. Filling the
/// field in would let ✓ alone restart the balance from an old figure.
struct OpeningBalanceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AppSettings.self) private var appSettings
    @AppStorage("app_base_currency") private var currencyCode = "EUR"

    /// Grows with the text: a fixed radius leaves large digits readable.
    @ScaledMetric private var hiddenBlur = 8.0

    @State private var amountText = ""
    @State private var day = Date.now
    @FocusState private var focusedField: Field?
    private enum Field { case amount }

    /// Read once: removing or saving mustn't change the form while it closes.
    private let current = AppSettings.storedOpeningBalance
    /// Pushed from Settings the back button already cancels.
    var showsCancel = true

    private var parsedAmount: Decimal? { AmountParser.parse(amountText) }
    private var keepsCurrent: Bool { current != nil && amountText.isEmpty }

    /// Same rule as `CurrencyAmountField`: readable while being typed, hidden otherwise.
    private var isTypedAmountHidden: Bool {
        appSettings.hideAmounts && focusedField == nil && !amountText.isEmpty
    }

    private var placeholder: String {
        guard let current else { return "0" }
        if appSettings.hideAmounts { return "••••" }
        return current.amountInBase(CurrencyService()).formatted(.number.precision(.fractionLength(0...2)))
    }

    private var amountBinding: Binding<String> {
        Binding(
            get: { amountText },
            set: { amountText = AmountParser.sanitizedInput($0) }
        )
    }

    private var currencySymbol: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        return formatter.currencySymbol ?? currencyCode
    }

    var body: some View {
        Form {
            Section {
                // Side by side; stacked at accessibility sizes, where the label would break mid-word.
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading))
                    : AnyLayout(HStackLayout())
                layout {
                    Text("Amount")
                        .foregroundStyle(.textMid)
                    HStack {
                        TextField("Amount", text: amountBinding, prompt: Text(verbatim: placeholder))
                            .textFieldStyle(.plain)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.textPrimary)
                            .monospacedDigit()
                            .frame(minWidth: 120)
                            .focused($focusedField, equals: .amount)
                            .blur(radius: isTypedAmountHidden ? hiddenBlur : 0)
                            .accessibilityLabel("Amount")
                            .accessibilityValue(isTypedAmountHidden
                                                ? String(localized: "Amount hidden")
                                                : amountText.isEmpty ? placeholder : amountText)
                            .accessibilityIdentifier("openingBalanceAmount")
                        Text(currencySymbol)
                            .foregroundStyle(.textMid)
                    }
                }
                if current == nil {
                    DatePicker("As of", selection: $day, in: ...Date.now, displayedComponents: .date)
                        .tint(.accentIndigo)
                }
            } footer: {
                if let current {
                    Text("The amount in grey is what you entered on \(current.day.formatted(.dateTime.day().month(.abbreviated))). Leave it to keep your balance, or type what your bank shows now to start again from today.")
                } else {
                    Text("What your bank showed on that day. Everything you record afterwards is added to it.")
                }
            }
            .appFormSectionBackground()

            if current != nil {
                Section {
                    Button("Remove balance", role: .destructive) {
                        appSettings.openingBalance = nil
                        dismiss()
                    }
                }
                .appFormSectionBackground()
            }
        }
        .appFormBackground()
        .keyboardFieldNavigation($focusedField, order: [.amount], hideFocusButtons: true)
        .readableWidth()
        .navigationTitle(current == nil ? "Set your balance" : "Update balance")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Same delay as AddGoalSheet: focusing while the presentation starts is unreliable.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { focusedField = .amount }
        }
        .toolbar {
            if showsCancel {
                // Icon only (#273): a toolbar word doesn't scale with Dynamic Type. The title is
                // still the VoiceOver label.
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(action: save) {
                    Image(systemName: "checkmark")
                }
                .accessibilityLabel("Save balance")
                .disabled(parsedAmount == nil && !keepsCurrent)
            }
        }
    }

    private func save() {
        if let parsedAmount {
            appSettings.openingBalance = OpeningBalance(
                amount: parsedAmount, currencyCode: currencyCode, asOf: current == nil ? day : .now
            )
        }
        dismiss()
    }
}

#Preview {
    NavigationStack {
        OpeningBalanceSheet()
    }
    .environment(AppSettings())
}
