//
//  TravelDetailSheet.swift
//  PersonalFinanceTraker
//

import SwiftData
import SwiftUI

/// The inside of a travel folder: what the trip cost, what is in it, and the fastest
/// way to add the next expense while you are still on the trip.
struct TravelDetailSheet: View {
    let travel: TravelSummary
    let members: [TransactionSnapshot]
    let materializationService: RecurrenceMaterializationService

    let onAddExpense: () -> Void
    let onRemoveMember: (TransactionSnapshot) -> Void
    let onRename: (String, String) -> Void
    let onDelete: () -> Void

    @Environment(TransactionListViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.categoryStyles) private var categoryStyles
    @AppStorage("app_base_currency") private var currencyCode = "EUR"

    @State private var showingRename = false
    @State private var showingDeleteConfirmation = false
    /// Edited on top of this sheet: the shell's own edit sheet sits underneath it (#469).
    @State private var editing: TransactionSnapshot?

    private var countLabel: String { TravelCountLabel.text(members.count) }

    private var report: TravelReport { TravelReport(members: members) }

    private var dateRangeText: String? {
        guard let start = report.startDate, let end = report.endDate else { return nil }
        return start.formatted(date: .abbreviated, time: .omitted)
            == end.formatted(date: .abbreviated, time: .omitted)
            ? start.formatted(date: .abbreviated, time: .omitted)
            : "\(start.formatted(date: .abbreviated, time: .omitted)) – \(end.formatted(date: .abbreviated, time: .omitted))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    totalCard
                    if report.count > 0 {
                        tripStats
                        categoryBreakdown
                    }
                    addExpenseButton
                    memberSection
                }
                .padding(24)
                .readableWidth()
            }
            .appBackground()
            .navigationTitle(travel.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Rename", systemImage: "pencil") { showingRename = true }
                        Button("Delete Travel", systemImage: "trash", role: .destructive) {
                            showingDeleteConfirmation = true
                        }
                    } label: {
                        Label("Travel options", systemImage: "ellipsis.circle")
                    }
                    // On the menu, not the page: the dialog opens from what it is attached to (#256).
                    // The folder is destructive, its contents are not — the message has to say so,
                    // or "Delete" reads as "delete €400 of history".
                    .confirmationDialog(
                        "Delete \(travel.name)?",
                        isPresented: $showingDeleteConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Travel", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("The \(countLabel) inside stay in your transactions — only the travel is removed.")
                    }
                }
            }
            .sheet(isPresented: $showingRename) {
                TravelFormSheet(name: travel.name, symbolName: travel.symbolName, isEditing: true, onSave: onRename)
            }
            .sheet(item: $editing) { item in
                NavigationStack {
                    EditAddTransactionView(item, repo: viewModel.repo, materializationService: materializationService)
                }
                .presentationBackground { AppBackground() }
            }
        }
    }

    private var totalCard: some View {
        // From the members, not `travel.total`: `travel` is a copy made when the trip was tapped.
        let total = report.net
        return GlassCard {
            VStack(spacing: 8) {
                Text("Total")
                    .font(.subheadline)
                    .foregroundStyle(.textDim)
                Text(
                    total,
                    format: .currency(code: currencyCode)
                        .sign(strategy: total == 0 ? .never : .always())
                )
                    .font(.title.bold())
                    .foregroundStyle(total == 0 ? Color.textMid : (total > 0 ? .positive : .negative))
                    .privacyBlur()
                Text(countLabel)
                    .font(.caption)
                    .foregroundStyle(.textDim)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        }
    }

    /// When the trip happened, how long it lasted, and what a day of it cost.
    private var tripStats: some View {
        GlassCard {
            VStack(spacing: 12) {
                if let dateRangeText {
                    statRow(String(localized: "Dates"), Text(dateRangeText))
                    Divider().overlay(Color.hairline)
                }
                statRow(
                    String(localized: "Duration"),
                    Text(TravelCountLabel.days(report.dayCount))
                )
                Divider().overlay(Color.hairline)
                statRow(
                    String(localized: "Per day"),
                    Text(report.perDay, format: .currency(code: currencyCode)).privacyBlur()
                )
                // Only worth a row when something was actually paid back — otherwise it
                // is a permanent "0,00 €" that means nothing.
                if report.refunded > 0 {
                    Divider().overlay(Color.hairline)
                    statRow(
                        String(localized: "Refunded"),
                        Text(report.refunded, format: .currency(code: currencyCode))
                            .foregroundStyle(.positive)
                            .privacyBlur()
                    )
                }
            }
        }
    }

    private func statRow(_ label: String, _ value: some View) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.textDim)
            Spacer()
            value
                .font(.subheadline.bold())
                .foregroundStyle(.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    /// Where the money went. A bar per category rather than a pie: this is a ranking,
    /// and bars stay readable at accessibility text sizes where a pie's labels do not.
    private var categoryBreakdown: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Where it went")
                .font(.subheadline)
                .foregroundStyle(.textDim)

            GlassCard {
                VStack(spacing: 12) {
                    ForEach(report.categories) { entry in
                        categoryBar(entry)
                    }
                }
            }
        }
    }

    private func categoryBar(_ entry: TravelReport.CategorySpend) -> some View {
        let share = report.spent > 0
            ? Double(truncating: (entry.amount / report.spent) as NSDecimalNumber)
            : 0
        // The breakdown lists expenses only (TravelReport.categories).
        let info = categoryStyles.info(for: entry.category, type: .expense)

        let symbol = Image(systemName: info.symbol)
            .font(.caption)
            .foregroundStyle(info.color)
            .frame(width: 16)
        let name = Text(entry.category.removingLeadingEmoji.localizedCategoryDisplay)
            .font(.subheadline)
            .foregroundStyle(.textPrimary)
        let amount = Text(entry.amount, format: .currency(code: currencyCode))
            .font(.subheadline.bold())
            .foregroundStyle(.textPrimary)
            .privacyBlur()

        return VStack(alignment: .leading, spacing: 4) {
            // At accessibility sizes the amount drops under the name, so it never wraps
            // mid-number (#475). `AnyLayout` keeps the same views across the switch, which the
            // audit's Dynamic Type check needs: `ViewThatFits` swapped them and it flagged the amount.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                HStack(spacing: 8) {
                    symbol
                    name
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 8)
                }
                amount
            }
            // The share is also stated in the accessibility value below, so the bar is
            // never the only way to read the proportion.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.hairline)
                    Capsule()
                        .fill(info.color)
                        .frame(width: max(2, geo.size.width * share))
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text("\(Int((share * 100).rounded()))%"))
    }

    // The one obvious primary action: this is why tagging can stay explicit without
    // becoming a chore — on the trip you open the travel, not the general add flow.
    private var addExpenseButton: some View {
        Button(action: onAddExpense) {
            Label("Add expense", systemImage: "plus.circle.fill")
                .font(.headline)
                .foregroundStyle(Color.primaryActionForeground)
                .frame(maxWidth: .infinity)
                .padding()
                .glassEffect(.regular.tint(Color.accentIndigo).interactive())
        }
    }

    @ViewBuilder
    private var memberSection: some View {
        if members.isEmpty {
            ContentUnavailableView(
                "No expenses yet",
                systemImage: "tray",
                description: Text("Add the first expense of this travel, or tag an existing one from its edit screen.")
            )
            .padding(.top, 8)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Expenses")
                    .font(.subheadline)
                    .foregroundStyle(.textDim)

                GlassCard {
                    // Spacing and divider inset both match RecentTransactionsSectionView —
                    // same row component, so the two lists must not read differently.
                    VStack(spacing: 8) {
                        ForEach(Array(members.enumerated()), id: \.element.id) { index, item in
                            Button {
                                editing = item
                            } label: {
                                TransactionItemView(item: item)
                            }
                            .buttonStyle(.plain)
                            // Not a swipe action: these rows live in a VStack inside a
                            // ScrollView, and swipeActions only exist inside a List.
                            .contextMenu {
                                Button("Remove from travel", systemImage: "airplane.departure", role: .destructive) {
                                    onRemoveMember(item)
                                }
                            }

                            if index < members.count - 1 {
                                // Negative inset cancels GlassCard's flat 16pt padding so
                                // the rule runs to the card edge, as it does on Dashboard.
                                Divider().overlay(Color.hairline).padding(.horizontal, -16)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Saved in an in-memory store, so a row tapped in the preview opens a working editor.
@MainActor
private func previewSheet(_ travel: TravelSummary, _ models: [TransactionModel]) -> some View {
    let schema = Schema([TransactionModel.self, CategoryModel.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [config])
    for model in models { container.mainContext.insert(model) }
    try? container.mainContext.save()
    return TravelDetailSheet(
        travel: travel,
        members: models.map { TransactionSnapshot($0) },
        materializationService: RecurrenceMaterializationService(),
        onAddExpense: {}, onRemoveMember: { _ in }, onRename: { _, _ in }, onDelete: {}
    )
    .environment(TransactionListViewModel(repo: TransactionActor.make(container)))
    .environment(DataChangedSignal())
    .modelContainer(container)
}

#Preview {
    previewSheet(
        TravelSummary(
            id: UUID(), name: "Barcellona Travel", symbolName: "airplane",
            total: -400, count: 2, anchorDate: Date()
        ),
        [
            TransactionModel(timestamp: Date(), amount: -250, note: "Hotel", category: "🏨 Travel"),
            TransactionModel(timestamp: Date(), amount: -150, note: "Flights", category: "🏨 Travel"),
        ]
    )
}

#Preview("Empty") {
    previewSheet(
        TravelSummary(
            id: UUID(), name: "Not started yet", symbolName: "backpack",
            total: 0, count: 0, anchorDate: Date()
        ),
        []
    )
}
