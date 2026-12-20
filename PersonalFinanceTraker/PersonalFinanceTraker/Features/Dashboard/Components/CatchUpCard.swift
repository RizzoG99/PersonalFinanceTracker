//
//  CatchUpCard.swift
//  PersonalFinanceTraker
//

import SwiftUI

/// Missed days of the last week (#494), each with a one-tap "No spending" or an "Add" dated to
/// that day. Shows no amounts, so Hide amounts has nothing to hide here.
struct CatchUpCard: View {
    let days: [Date]
    let onNoSpending: (Date) -> Void
    let onAdd: (Date) -> Void

    var body: some View {
        GlassCard(borderRadius: 18) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Catch up")
                        .font(.headline)
                        .foregroundStyle(.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Days without a check-in")
                        .font(.subheadline)
                        .foregroundStyle(.textDim)
                }
                ForEach(days, id: \.self) { day in
                    CatchUpRow(day: day, onNoSpending: { onNoSpending(day) }, onAdd: { onAdd(day) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CatchUpRow: View {
    let day: Date
    let onNoSpending: () -> Void
    let onAdd: () -> Void

    private var dayText: String {
        day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    var body: some View {
        // Beside the date when it fits, then under it, then stacked at the largest text sizes.
        // The buttons never wrap, so a layout that is too narrow is rejected, not squeezed.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                dateLabel
                Spacer(minLength: 8)
                buttons(.horizontal)
            }
            VStack(alignment: .leading, spacing: 8) {
                dateLabel
                buttons(.horizontal)
            }
            VStack(alignment: .leading, spacing: 8) {
                dateLabel
                buttons(.vertical)
            }
        }
    }

    private var dateLabel: some View {
        Text(dayText)
            .font(.subheadline.bold())
            .foregroundStyle(.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func buttons(_ axis: Axis) -> some View {
        let layout = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        return layout {
            Button("No spending", action: onNoSpending)
                .secondaryButtonStyle()
                .accessibilityLabel(Text("No spending on \(dayText)"))
                .accessibilityIdentifier("catchUpNoSpend")
            Button("Add", action: onAdd)
                .secondaryButtonStyle()
                .accessibilityLabel(Text("Add transaction on \(dayText)"))
                .accessibilityIdentifier("catchUpAdd")
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .controlSize(.regular)
    }
}

#Preview {
    CatchUpCard(
        days: [-2, -6].compactMap { Calendar.current.date(byAdding: .day, value: $0, to: .now) },
        onNoSpending: { _ in },
        onAdd: { _ in }
    )
    .padding()
    .appBackground()
}
