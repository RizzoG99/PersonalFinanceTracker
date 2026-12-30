//
//  IPadLedgerTable.swift
//  PersonalFinanceTraker
//

import SwiftUI
import SwiftData

/// The iPad Activity screen: a real sortable, multi-selectable ledger rather than iPhone's
/// grouped card list.
///
/// This is the screen the "catching up on a backlog" use case actually needs — columns you can
/// sort, range-select with ⇧-click, and bulk-edit. iPhone's `ActivityView` is untouched and
/// stays the grouped list, which is the right shape for a narrow screen.
///
/// Everything here binds to the same `TransactionListViewModel` iPhone uses: the filtering,
/// bulk edits and recurrence-deletion scope logic are reused, not reimplemented.
struct IPadLedgerTable: View {
    @Environment(TransactionListViewModel.self) private var viewModel
    let materializationService: RecurrenceMaterializationService
    @Binding var showingAddItemView: Bool
    /// The shell owns the Travels sheet, so this only asks for it.
    @Binding var showingTravelsView: Bool

    @State private var sortOrder = [KeyPathComparator(\TransactionSnapshot.timestamp, order: .reverse)]
    @State private var showCategorySheet = false
    @State private var showAmountSheet = false
    @State private var showNoteSheet = false
    @State private var showTravelPicker = false
    @FocusState private var searchFocused: Bool

    private var rows: [TransactionSnapshot] {
        Self.sorted(viewModel.filteredItems, using: sortOrder)
    }

    /// By category, rows are grouped first so each name is translated once per row: translating
    /// inside every comparison made sorting 5,000 rows about ten times slower.
    static func sorted(
        _ items: [TransactionSnapshot], using order: [KeyPathComparator<TransactionSnapshot>]
    ) -> [TransactionSnapshot] {
        guard let first = order.first, first.keyPath == \TransactionSnapshot.categoryDisplay else {
            return items.sorted(using: order)
        }
        let groups = Dictionary(grouping: items, by: \.categoryDisplay)
        return groups.keys
            .sorted(using: String.StandardComparator(.localizedStandard, order: first.order))
            .flatMap { groups[$0, default: []].sorted(using: order.dropFirst()) }
    }

    /// Written out rather than via `@Bindable` so the table's selection stays the view model's
    /// `selectedIDs` — the same set the bulk-edit actions already operate on.
    private var selection: Binding<Set<TransactionSnapshot.ID>> {
        Binding(
            get: { viewModel.selectedIDs },
            set: { viewModel.selectedIDs = $0 }
        )
    }

    private var searchText: Binding<String> {
        Binding(
            get: { viewModel.searchText },
            set: { viewModel.searchText = $0 }
        )
    }

    // Split into three stages — ledger / dialogs / sheets. As one chain the type-checker times
    // out; this is purely a compile-time concern, the composition is unchanged.
    var body: some View {
        ledger
            .modifier(BulkEditSheets(
                showCategory: $showCategorySheet,
                showAmount: $showAmountSheet,
                showNote: $showNoteSheet,
                showTravel: $showTravelPicker,
                viewModel: viewModel,
                materializationService: materializationService
            ))
            .onAppear { viewModel.load() }
    }

    private var ledger: some View {
        table
            .tableStyle(.inset)
        .frame(maxWidth: .infinity)
        .clipped()
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: TransactionSnapshot.ID.self) { ids in
            contextMenu(for: ids)
        } primaryAction: { ids in
            // Double-click / primary action opens the row in the shared inspector.
            if let id = ids.first, let item = rows.first(where: { $0.id == id }) {
                viewModel.transactionToEdit = item
            }
        }
        .navigationTitle("Activity")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Travels", systemImage: "airplane") { showingTravelsView = true }
                    .tint(Color.textPrimary) // neutral, as on iPhone (#257)
            }
        }
        .searchable(text: searchText, prompt: "Search transactions...")
        .searchFocused($searchFocused)
        .keyboardAction("f", title: "Find") { searchFocused = true }
        // ⌘↵ rather than bare ↵: an unmodified Return would be stolen from the search field.
        .keyboardAction(.return, title: "Open") { openSelected() }
        .appBackground()
        .overlay {
            if rows.isEmpty {
                emptyState
            }
        }
        // A bar, not an inset: rows scrolling under the chips fade out with the system's edge
        // effect, so the row needs no background of its own (#159).
        .safeAreaBar(edge: .top) {
            filterChipsHeader
        }
        .safeAreaInset(edge: .bottom) {
            if !viewModel.selectedIDs.isEmpty {
                selectionBar
            }
        }
        .confirmationDialog(
            "This is part of a recurring series",
            isPresented: recurringDeletionPresented,
            titleVisibility: .visible
        ) {
            Button("This transaction", role: .destructive) {
                viewModel.applyRecurrenceDeletionScope(.thisOnly)
            }
            Button("This and future", role: .destructive) {
                viewModel.applyRecurrenceDeletionScope(.thisAndFuture)
            }
            Button("Cancel", role: .cancel) { viewModel.pendingRecurrenceDeletion = nil }
        }
    }

    /// The bulk-edit sheets, reused as-is from the iPhone Activity screen.
    private struct BulkEditSheets: ViewModifier {
        @Binding var showCategory: Bool
        @Binding var showAmount: Bool
        @Binding var showNote: Bool
        @Binding var showTravel: Bool
        let viewModel: TransactionListViewModel
        let materializationService: RecurrenceMaterializationService

        func body(content: Content) -> some View {
            content
                .sheet(isPresented: $showCategory) {
                    BulkCategoryPickerSheet(repo: viewModel.repo) { category in
                        viewModel.bulkSetCategory(category)
                        showCategory = false
                    }
                    .presentationBackground { AppBackground() }
                }
                .sheet(isPresented: $showAmount) {
                    AmountBulkEditSheet(count: viewModel.selectedIDs.count) { magnitude in
                        viewModel.bulkSetAmount(Decimal(magnitude))
                        showAmount = false
                    }
                    .presentationBackground { AppBackground() }
                }
                .sheet(isPresented: $showNote) {
                    DescriptionBulkEditSheet(count: viewModel.selectedIDs.count) { note in
                        viewModel.bulkSetNote(note)
                        showNote = false
                    }
                    .presentationBackground { AppBackground() }
                }
                .sheet(isPresented: $showTravel) {
                    NavigationStack {
                        TravelsView(
                            materializationService: materializationService,
                            mode: .movingSelection,
                            selectionHasTravel: viewModel.selectionHasTravel
                        )
                    }
                    .presentationBackground { AppBackground() }
                }
        }
    }

    // MARK: - Table

    /// Split out from `body`, and every cell extracted into its own small view, because the
    /// combined `Table` + four columns + modifier chain repeatedly blew the type-checker's
    /// time budget as one expression.
    /// Column minimums have to stay small enough that their sum — plus the selection column and
    /// the inset style's padding — fits the detail column of a *portrait* iPad with the sidebar
    /// shown (~420pt on the smaller devices). When they don't, the Table lays out wider than its
    /// column and paints leftward underneath the sidebar instead of compressing (issue #51).
    /// Current sum is ~344pt; keep it under ~380 if a column is ever added.
    private var table: some View {
        Table(rows, selection: selection, sortOrder: $sortOrder) {
            TableColumn("Date", value: \.timestamp) { item in
                DateCell(date: item.timestamp)
            }
            .width(min: 64, ideal: 100, max: 150)

            TableColumn("Description", value: \.note) { item in
                DescriptionCell(note: item.note, category: item.categoryDisplay)
            }
            .width(min: 100)

            // Sorts by the name on screen, not the stored English one.
            TableColumn("Category", value: \.categoryDisplay) { item in
                CategoryCell(
                    name: item.categoryDisplay,
                    systemImage: item.categorySystemImage ?? CategoryInfo.info(for: item.category).symbol,
                    colorToken: item.categoryColorToken
                )
            }
            .width(min: 90, ideal: 160)

            TableColumn("Amount", value: \.amount) { item in
                AmountCell(amount: item.amount, currencyCode: item.currencyCode)
            }
            .width(min: 90, ideal: 130, max: 200)
        }
    }

    // MARK: - Cells

    private struct DateCell: View {
        let date: Date

        var body: some View {
            Text(date, format: .dateTime.day().month(.abbreviated).year())
                .foregroundStyle(.textMid)
        }
    }

    private struct DescriptionCell: View {
        let note: String
        let category: String

        var body: some View {
            // Falls back to the category when there's no note — same rule the iPhone row uses.
            Text(note.isEmpty ? category : note)
                .foregroundStyle(.textPrimary)
        }
    }

    private struct CategoryCell: View {
        let name: String
        let systemImage: String
        let colorToken: String?

        var body: some View {
            let tint = Color(categoryToken: colorToken ?? "categoryIndigo")
            return Label {
                Text(name).foregroundStyle(.textMid)
            } icon: {
                Image(systemName: systemImage).foregroundStyle(tint)
            }
        }
    }

    /// Extracted because inlining these in the `TableColumn` builder blew the type-checker's
    /// time budget.
    private struct AmountCell: View {
        let amount: Decimal
        let currencyCode: String

        var body: some View {
            // Always-signed: income reads "+€12,34", expenses "-€12,34". This matches
            // TransactionItemView on the Home screen and ImportResultView — the direction
            // of a transaction never depends on colour alone (WCAG 1.4.1).
            Text(amount, format: .currency(code: currencyCode).sign(strategy: .always()))
                .monospacedDigit()
                .foregroundStyle(amount < 0 ? Color.negative : Color.positive)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .privacyBlur()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.hasNoTransactions {
            EmptyStateView(
                icon: "tray",
                message: "No transactions yet",
                subtitle: "Add your first transaction to start tracking.",
                actionTitle: "Add Transaction",
                action: { showingAddItemView = true }
            )
        } else {
            ContentUnavailableView.search(text: viewModel.searchText)
        }
    }

    /// Persistent filter chip row moved out of toolbar so sheets don't cause it to
    /// disappear. The chips remain visible while their own popovers/sheets are presented.
    private var filterChipsHeader: some View {
        FilterChipsView()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }

    /// Titles while they fit, icons in a narrow column, and a sideways scroll beside an open
    /// inspector, so every action stays reachable.
    private var selectionBar: some View {
        ViewThatFits(in: .horizontal) {
            selectionActions
            selectionActions.labelStyle(.iconOnly)
            ScrollView(.horizontal) {
                selectionActions.labelStyle(.iconOnly)
            }
        }
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var selectionActions: some View {
        HStack(spacing: 16) {
            Text("\(viewModel.selectedIDs.count) selected")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.textMid)
            Spacer()
            Button("Category", systemImage: "tag") { showCategorySheet = true }
            Button("Amount", systemImage: "eurosign.circle") { showAmountSheet = true }
            Button("Description", systemImage: "text.alignleft") { showNoteSheet = true }
            Button("Travel", systemImage: "airplane") { showTravelPicker = true }
            Button("Delete", systemImage: "trash", role: .destructive) { deleteSelected() }
                .keyboardShortcut(.delete, modifiers: [])
            Button("Done") { viewModel.deselectAll() }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func contextMenu(for ids: Set<TransactionSnapshot.ID>) -> some View {
        if let id = ids.first, ids.count == 1, let item = rows.first(where: { $0.id == id }) {
            Button("Edit", systemImage: "pencil") { viewModel.transactionToEdit = item }
        }
        if !ids.isEmpty {
            Button("Set Category…", systemImage: "tag") {
                viewModel.selectedIDs = ids
                showCategorySheet = true
            }
            Button("Move to Travel…", systemImage: "airplane") {
                viewModel.selectedIDs = ids
                showTravelPicker = true
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                viewModel.selectedIDs = ids
                deleteSelected()
            }
        }
    }

    // MARK: - Actions

    /// Only for a single selection — opening the inspector on one of five selected rows would be
    /// a guess about which one the user meant.
    private func openSelected() {
        guard viewModel.selectedIDs.count == 1,
              let id = viewModel.selectedIDs.first,
              let item = rows.first(where: { $0.id == id }) else { return }
        viewModel.transactionToEdit = item
    }

    /// Routes through the same per-item delete iPhone uses so the recurring-series prompt still
    /// fires — a recurring row must not vanish before the user picks a scope.
    private func deleteSelected() {
        let selected = rows.filter { viewModel.selectedIDs.contains($0.id) }
        guard !selected.isEmpty else { return }
        if let recurring = selected.first(where: { $0.recurrenceRuleId != nil }), selected.count == 1 {
            viewModel.pendingRecurrenceDeletion = recurring
            return
        }
        for item in selected where item.recurrenceRuleId == nil {
            viewModel.delete(item)
        }
        viewModel.deselectAll()
    }

    private var recurringDeletionPresented: Binding<Bool> {
        Binding(
            get: { viewModel.pendingRecurrenceDeletion != nil },
            set: { if !$0 { viewModel.pendingRecurrenceDeletion = nil } }
        )
    }
}
