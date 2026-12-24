//
//  InsightsView.swift
//  PersonalFinanceTraker
//

import SwiftUI
import SwiftData

struct CompassView: View {
    @State private var viewModel: CompassViewModel
    @Binding var showingAddItemView: Bool
    var onScanned: ((ReceiptScan) -> Void)? = nil

    init(viewModel: CompassViewModel, showingAddItemView: Binding<Bool>, onScanned: ((ReceiptScan) -> Void)? = nil) {
        _viewModel = State(wrappedValue: viewModel)
        _showingAddItemView = showingAddItemView
        self.onScanned = onScanned
    }

    private static let explorerId = "breakdown-explorer"
    @State private var isJumpingToExplorer = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                // Not lazy (#487): rebuilding the recap card on the way back up snapped the page to
                // the last programmatic target.
                VStack(spacing: 24) {
                    if let recap = viewModel.monthlyRecap {
                        MonthlyRecapCard(recap: recap) {
                            let last = Calendar.current.date(byAdding: .day, value: -1, to: recap.cycleEnd) ?? recap.cycleEnd
                            viewModel.explorerPeriod = .custom(from: recap.cycleStart, through: last)
                            // The explorer can be below the fold (small screen, large text):
                            // bring it up so the tap visibly does something.
                            isJumpingToExplorer = true
                            withAnimation { proxy.scrollTo(Self.explorerId, anchor: .top) }
                        }
                    }
                    BreakdownExplorerSection(viewModel: viewModel)
                        .id(Self.explorerId)
                    HealthScoreSection(
                        healthScore: viewModel.healthScore,
                        snapshots: viewModel.scoreSnapshots,
                        payCycleStartDay: AppSettings.storedStartDay,
                        ignoreSubscriptions: Binding(
                            get: { viewModel.ignoreSubscriptions },
                            set: { viewModel.ignoreSubscriptions = $0 }
                        ),
                        showingDetail: $viewModel.showingHealthScoreDetail
                    )
                    HabitsSection(observations: viewModel.habitObservations)
                }
                .padding(16)
            }
            // #487: the large title collapses mid-scroll and leaves the first target 52 pt off,
            // so aim again as soon as the top inset shrinks.
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { old, new in
                guard isJumpingToExplorer, new < old else { return }
                isJumpingToExplorer = false
                // Ease-out starts at full speed, so the re-aim doesn't read as a stop.
                withAnimation(.easeOut(duration: 0.35)) { proxy.scrollTo(Self.explorerId, anchor: .top) }
            }
            // A jump that didn't collapse the title must not fire on a later scroll.
            .onScrollPhaseChange { old, new in
                if new == .interacting || (old == .animating && new == .idle) { isJumpingToExplorer = false }
            }
            }
            .navigationDestination(for: ExplorerDrillDown.self) { drillDown in
                CategoryTransactionsView(drillDown: drillDown, viewModel: viewModel)
            }
            .navigationTitle("Insights")
            .navigationBarTitleDisplayMode(.large)
            .appToolbar(showingAddItemView: $showingAddItemView, onScanned: onScanned)
            .appBackground()
        }
        .payCycleAware {
            PerformanceAuditRecorder.event("Insights.load.trigger", metadata: "source=payCycleAware")
            viewModel.load()
        }
        .onChange(of: showingAddItemView) { _, isShowing in
            if !isShowing {
                PerformanceAuditRecorder.event("Insights.load.trigger", metadata: "source=addSheetDismiss")
                viewModel.load()
            }
        }
    }
}

// MARK: - Preview

// Hoisted out of #Preview: the macro expansion trips a type-checker crash on TransactionActor construction
@MainActor private func compassPreview() -> some View {
    let schema = Schema([TransactionModel.self, CategoryModel.self, CreditCardModel.self, GoalModel.self, TravelModel.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [config])
    SampleData.populateModelContext(container.mainContext)
    let repo: any ITransactionRepository = TransactionActor(modelContainer: container)
    return CompassView(
        viewModel: CompassViewModel(repo: repo),
        showingAddItemView: .constant(false)
    )
        .environment(ProfileViewModel())
        .modelContainer(container)
}

#Preview { compassPreview() }
