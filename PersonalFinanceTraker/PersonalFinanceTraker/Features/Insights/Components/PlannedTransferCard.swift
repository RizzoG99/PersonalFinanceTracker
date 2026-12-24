//
//  PlannedTransferCard.swift
//  PersonalFinanceTraker
//

import SwiftData
import SwiftUI

/// Goal detail's notice for a recurring transfer that records nothing by itself (#471).
struct PlannedTransferCard: View {
    let transfer: CompassViewModel.PlannedTransfer
    /// "I saved it", offered only when a due date went by; called with that date.
    let onSaved: (Date) -> Void
    let onEdit: () -> Void

    private var amount: String {
        abs(transfer.rule.amount).formatted(.currency(code: transfer.rule.currencyCode))
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("The recurring transfer of \(amount) isn't recorded automatically. This goal grows only when you record it.")
                            .foregroundStyle(.textPrimary)
                            .privacyBlur()
                        if let due = transfer.missedDue {
                            Text("Due \(due.formatted(.dateTime.day().month(.abbreviated))), not recorded yet")
                                .bold()
                                .foregroundStyle(.textPrimary)
                        }
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "hand.tap")
                        .foregroundStyle(.textMid)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plannedTransferNotice")

                if let due = transfer.missedDue {
                    Button { onSaved(due) } label: { Text("I saved it").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityHint("Opens the transfer, ready to save")
                        .accessibilityIdentifier("plannedTransferSavedButton")
                }
                Button(action: onEdit) { Text("Edit recurring transfer").frame(maxWidth: .infinity) }
                    .secondaryButtonStyle()
                    .accessibilityIdentifier("editRecurringTransferButton")
            }
        }
        .tint(.accentIndigo)
        .controlSize(.large)
    }
}

#Preview {
    let schema = Schema([RecurrenceRule.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [config])
    let rule = RecurrenceRule(
        frequency: .monthly, interval: 1, startDate: .now, autoRecord: false,
        amount: -200, note: "", category: "→ Holiday", currencyCode: "EUR", goalId: UUID()
    )
    container.mainContext.insert(rule)
    return PlannedTransferCard(
        transfer: .init(rule: RecurrenceRuleSnapshot(rule), missedDue: .now),
        onSaved: { _ in },
        onEdit: {}
    )
    .padding()
    .appBackground()
    .modelContainer(container)
}
