//
//  DailyLoggingHabitCard.swift
//  PersonalFinanceTraker
//

import SwiftUI

struct DailyLoggingHabitCard: View {
    let transactionStatus: DailyLoggingStatus
    let checkInStatus: DailyCheckInStatus
    let templates: [QuickTransactionTemplate]
    let showsReminderPrompt: Bool
    let showsPermissionBanner: Bool
    let onAdd: () -> Void
    let onRepeat: (QuickTransactionTemplate) -> Void
    let onCompleteNoSpend: () -> Void
    let onUndoNoSpend: () -> Void
    let onSetReminder: () -> Void
    let onDismissReminder: () -> Void
    let onOpenSettings: () -> Void
    let onDismissPermissionBanner: () -> Void

    var body: some View {
        GlassCard(borderRadius: 18) {
            VStack(alignment: .leading, spacing: 12) {
                DailyLoggingHabitHeader(state: checkInStatus.state)
                if checkInStatus.isComplete {
                    DailyCheckInSummaryView(
                        transactionStatus: transactionStatus,
                        checkInStatus: checkInStatus,
                        onUndoNoSpend: onUndoNoSpend
                    )
                } else {
                    DailyCheckInActionsView(
                        templates: templates,
                        onAdd: onAdd,
                        onRepeat: onRepeat,
                        onCompleteNoSpend: onCompleteNoSpend
                    )
                }
                if showsPermissionBanner {
                    DailyLoggingPermissionBanner(
                        onOpenSettings: onOpenSettings,
                        onDismiss: onDismissPermissionBanner
                    )
                } else if showsReminderPrompt {
                    DailyLoggingReminderPrompt(
                        onSetReminder: onSetReminder,
                        onDismissReminder: onDismissReminder
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct DailyLoggingHabitHeader: View {
    let state: DailyCheckInState

    var body: some View {
        HStack(spacing: 12) {
            FinancialPulseIndicator(state: state)
            VStack(alignment: .leading, spacing: 2) {
                Text("Financial Pulse")
                    .font(.headline)
                    .foregroundStyle(.textPrimary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.textDim)
            }
            Spacer(minLength: 0)
        }
    }

    private var subtitle: LocalizedStringKey {
        switch state {
        case .pending:
            "Take a moment to check today"
        case .transactionLogged:
            "Today's check-in is complete"
        case .noSpendConfirmed:
            "Today's check-in is complete"
        }
    }
}

private struct DailyCheckInSummaryView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let transactionStatus: DailyLoggingStatus
    let checkInStatus: DailyCheckInStatus
    let onUndoNoSpend: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    metricStack
                } else {
                    ViewThatFits(in: .horizontal) {
                        metricRow
                        metricStack
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if checkInStatus.state == .noSpendConfirmed {
                Button("Undo check-in", systemImage: "arrow.uturn.backward", action: onUndoNoSpend)
                    .buttonStyle(.plain)
                    .foregroundStyle(.accentIndigo)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityHint("Marks today as needing a check-in again")
            }
        }
    }

    private var metricRow: some View {
        HStack(spacing: 12) {
            primaryMetric
            Divider()
                .frame(height: 32)
            DailyCheckInMetric(
                title: "\(checkInStatus.currentStreakDays) days in a row",
                systemImage: "flame.fill"
            )
            Spacer(minLength: 0)
        }
    }

    private var metricStack: some View {
        VStack(alignment: .leading, spacing: 8) {
            primaryMetric
            DailyCheckInMetric(
                title: "\(checkInStatus.currentStreakDays) days in a row",
                systemImage: "flame.fill"
            )
        }
    }

    private var primaryMetric: some View {
        DailyCheckInMetric(
            title: transactionStatus.hasLoggedToday
                ? "\(transactionStatus.todayCount) transactions today"
                : "No spending today",
            systemImage: transactionStatus.hasLoggedToday ? "checkmark.circle.fill" : "checkmark.seal.fill"
        )
    }
}

private struct DailyCheckInMetric: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.accentIndigo)
            Text(title)
                .foregroundStyle(.textPrimary)
        }
        .font(.subheadline.bold())
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct DailyCheckInActionsView: View {
    let templates: [QuickTransactionTemplate]
    let onAdd: () -> Void
    let onRepeat: (QuickTransactionTemplate) -> Void
    let onCompleteNoSpend: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let primaryTemplate = templates.first {
                DailyRepeatButton(template: primaryTemplate, isPrimary: true) {
                    onRepeat(primaryTemplate)
                }

                ForEach(templates.dropFirst()) { template in
                    DailyRepeatButton(template: template, isPrimary: false) {
                        onRepeat(template)
                    }
                }
            }

            DailyAddButton(isPrimary: templates.isEmpty, action: onAdd)

            Button("Confirm no spending", systemImage: "checkmark.circle", action: onCompleteNoSpend)
                .buttonStyle(.plain)
                .foregroundStyle(.accentIndigo)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityHint("Completes today's check-in without adding a transaction")
        }
    }
}

private struct DailyRepeatButton: View {
    @Environment(AppSettings.self) private var settings: AppSettings?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let template: QuickTransactionTemplate
    let isPrimary: Bool
    let action: () -> Void

    private var amountHidden: Bool { settings?.hideAmounts ?? false }

    var body: some View {
        // The indigo tint sits on the prominent branch only: on the button itself it would
        // override the secondary style's neutral tint.
        if isPrimary {
            repeatButton
                .buttonStyle(.borderedProminent)
                .tint(.accentIndigo)
        } else {
            repeatButton
                .secondaryButtonStyle()
        }
    }

    private var repeatButton: some View {
        // #219: at accessibility sizes the amount moves under the label (BalanceCardView.row's
        // pattern); in a row it keeps its full width and the label takes the "…".
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 8))
        return Button(action: action) {
            layout {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: template.isExpense ? "minus.circle.fill" : "plus.circle.fill")
                    Text("Log \(template.displayLabel)")
                        .font(isPrimary ? .subheadline.bold() : .subheadline)
                        .lineLimit(stacked ? nil : 1)
                }
                if !stacked { Spacer(minLength: 8) }
                Text(template.signedDisplayAmount)
                    .font(.subheadline)
                    .bold()
                    .lineLimit(1)
                    // Stacked, a huge amount shrinks rather than truncates; in a row it never has to.
                    .minimumScaleFactor(stacked ? 0.5 : 1)
                    .fixedSize(horizontal: !stacked, vertical: false)
                    .privacyBlur()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
        }
        .controlSize(.regular)
        // Stacked, a capsule's round ends would cut into the amount's corner.
        .buttonBorderShape(stacked ? .roundedRectangle(radius: 16) : .automatic)
        // Amount dropped from the label while hidden: this Button is a single
        // accessibility element, so its own label overrides whatever .privacyBlur()
        // does to the child Text — VoiceOver would otherwise still speak the real amount.
        .accessibilityLabel(amountHidden
            ? Text("Log \(template.displayLabel)")
            : Text("Log \(template.displayLabel), \(template.signedDisplayAmount)"))
        .accessibilityInputLabels([
            Text("Log"),
            Text(template.displayLabel),
        ])
    }
}

private struct DailyAddButton: View {
    let isPrimary: Bool
    let action: () -> Void

    var body: some View {
        if isPrimary {
            addButton
                .buttonStyle(.borderedProminent)
                .tint(.accentIndigo)
        } else {
            addButton
                .secondaryButtonStyle()
        }
    }

    private var addButton: some View {
        Button(action: action) {
            Label(isPrimary ? "Add Transaction" : "New transaction", systemImage: "plus.circle.fill")
                .frame(maxWidth: .infinity)
        }
        .controlSize(.regular)
        .accessibilityLabel(Text("Add new transaction"))
    }
}

private struct DailyLoggingReminderPrompt: View {
    let onSetReminder: () -> Void
    let onDismissReminder: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Label("Set daily reminder", systemImage: "bell.badge")
                .font(.subheadline)
                .foregroundStyle(.textMid)
            Spacer(minLength: 8)
            Button("Set", action: onSetReminder)
                .secondaryButtonStyle()
                .controlSize(.small)
            Button(action: onDismissReminder) {
                Label("Dismiss reminder prompt", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // 44 × 44 tap target in a 28 × 28 layout slot, so the row keeps its height.
            .padding(-8)
        }
        .padding(.top, 2)
    }
}

/// The reminder is on but iOS Settings blocks notifications (#494).
private struct DailyLoggingPermissionBanner: View {
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Notifications are off in iOS Settings, so your daily reminder can't reach you.", systemImage: "bell.slash")
                .font(.subheadline)
                .foregroundStyle(.textMid)
            HStack(spacing: 8) {
                Button("Open Settings", action: onOpenSettings)
                    .secondaryButtonStyle()
                    .controlSize(.small)
                Spacer(minLength: 8)
                Button(action: onDismiss) {
                    Label("Dismiss notifications banner", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                // Same 44 × 44 target in a smaller layout slot as the reminder prompt's dismiss.
                .padding(-8)
            }
        }
        .padding(.top, 2)
    }
}
