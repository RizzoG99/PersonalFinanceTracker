//
//  DashboardView.swift
//  PersonalFinanceTraker
//

import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(DashboardViewModel.self) private var viewModel
    @Environment(TransactionListViewModel.self) private var transactionListViewModel
    @Environment(DataChangedSignal.self) private var dataChanged
    @Binding var showingAddItemView: Bool
    @Binding var selectedTab: TabItem
    var onScanned: ((ReceiptScan) -> Void)? = nil
    /// Fixed expenses found by #188 waiting for a confirmation in Plan.
    var pendingFixedExpenses = 0
    @FocusState private var whatIfFocus: BalanceCardView.WhatIfField?
    @AppStorage("reminderEnabled") private var reminderEnabled = false
    @State private var showingNotificationsOff = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    GreetingHeaderView()
                    BalanceCardView(whatIfFocus: $whatIfFocus)
                    AccountBalanceCardView()
                    if let summary = viewModel.cycleSummary {
                        MonthCardView(summary: summary)
                    }
                    if pendingFixedExpenses > 0 {
                        Button { selectedTab = .plan } label: {
                            HStack {
                                Label("\(pendingFixedExpenses) fixed expenses to check", systemImage: "checklist")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                            .font(.subheadline)
                            .foregroundStyle(.accentIndigo)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens Plan")
                    }
                    if let callout = viewModel.anomalyCallout,
                       viewModel.dailyCheckInStatus.isComplete {
                        AnomalyCalloutView(message: callout.message) {
                            viewModel.dismissAnomaly()
                        }
                    }
                    if !viewModel.nearLimitBudgets.isEmpty {
                        Text("NEAR BUDGET LIMIT")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.textDim)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        GlassEffectContainer(spacing: 20) {
                            VStack(spacing: 20) {
                                ForEach(viewModel.nearLimitBudgets) { progress in
                                    BudgetProgressBarView(progress: progress) {
                                        transactionListViewModel.selectedCategory = progress.categoryName
                                        selectedTab = .activity
                                    }
                                }
                            }
                        }
                    }
                    if !viewModel.upcomingWeek.isEmpty {
                        UpcomingPreviewCard(charges: viewModel.upcomingWeek) { selectedTab = .plan }
                    }
                    if viewModel.hasNoTransactions {
                        EmptyStateView(
                            icon: "plus.circle",
                            message: "Add your first transaction",
                            subtitle: "Track an expense or income to see your balance grow.",
                            actionTitle: "Add Transaction",
                            action: { showingAddItemView = true }
                        )
                    }
                    if !viewModel.hasNoTransactions {
                        DailyLoggingHabitCard(
                            transactionStatus: viewModel.dailyLoggingStatus,
                            checkInStatus: viewModel.dailyCheckInStatus,
                            templates: viewModel.quickTransactionTemplates,
                            showsReminderPrompt: viewModel.showsReminderPrompt,
                            showsPermissionBanner: viewModel.showsPermissionBanner(remindersEnabled: reminderEnabled),
                            onAdd: { showingAddItemView = true },
                            onRepeat: { template in
                                Task {
                                    if await viewModel.repeatTemplate(template) {
                                        dataChanged.bump()
                                    }
                                }
                            },
                            onCompleteNoSpend: {
                                viewModel.completeNoSpendCheckIn()
                            },
                            onUndoNoSpend: {
                                viewModel.undoNoSpendCheckIn()
                            },
                            onSetReminder: {
                                Task {
                                    let granted = await ReminderService.shared.requestPermission()
                                    if granted {
                                        viewModel.markReminderPromptAccepted()
                                    } else {
                                        showingNotificationsOff = true
                                    }
                                }
                            },
                            onDismissReminder: {
                                viewModel.dismissReminderPrompt()
                            },
                            onOpenSettings: { ReminderService.openSettings() },
                            onDismissPermissionBanner: { viewModel.dismissPermissionBanner() }
                        )
                        if !viewModel.catchUpDays.isEmpty {
                            CatchUpCard(
                                days: viewModel.catchUpDays,
                                onNoSpending: { viewModel.confirmNoSpend(on: $0) },
                                onAdd: { viewModel.requestAdd(on: $0) }
                            )
                        }
                    }
                    if !viewModel.recentTransactions.isEmpty {
                        RecentTransactionsSectionView()
                    }
                }
                .padding(16)
            }
            .accessibilityIdentifier("homeDashboard")  // scopes UI-test scrolling to Home
            .keyboardFieldNavigation($whatIfFocus, order: [.amount], hideFocusButtons: true)
            .safeAreaPadding(.bottom, 128)
            .navigationBarTitleDisplayMode(.inline)
            .appToolbar(showingAddItemView: $showingAddItemView, onScanned: onScanned)
            // Inside the NavigationStack, not at the app root: TabView hosts each tab in its
            // own opaque view controller, so an ancestor background never shows through here.
            .appBackground()
        }
        .task { viewModel.load() }
        .notificationsOffAlert(isPresented: $showingNotificationsOff)
    }
}


#Preview {
    let schema = Schema([TransactionModel.self, CategoryModel.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [config])
    SampleData.populateModelContext(container.mainContext)
    let repo = TransactionActor.make(container)
    let dashVM = DashboardViewModel(repo: repo)
        return DashboardView(showingAddItemView: .constant(false), selectedTab: .constant(.home))
        .environment(dashVM)
        .environment(TransactionListViewModel(repo: repo))
        .environment(ProfileViewModel())
        .environment(DataChangedSignal())
        .environment(AppSettings())
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
