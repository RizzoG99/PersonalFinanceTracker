//
//  MainTabView.swift
//  PersonalFinanceTraker
//
//  Created by Gabriele Rizzo on 21/09/25.
//

import SwiftUI
import SwiftData

struct MainTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FeatureDiscoveryCoordinator.self) private var featureDiscovery
    @AppStorage("app_base_currency") private var baseCurrency: String = Locale.current.currency?.identifier ?? "EUR"
    @AppStorage("pending_widget_destination") private var pendingWidgetDestination = ""
    // Seeded from `AppShellModels.selectedTab` and written back on change (below), so the tab
    // the user was on survives the shell being torn down and rebuilt on lock/unlock.
    @State private var selectedTab: TabItem
    /// The Add Transaction sheet's presentation *and* everything it opens with, in one value.
    ///
    /// This used to be a `Bool` plus separate `@State` for the draft and the scan, presented with
    /// `.sheet(isPresented:)`. That loses the payload on the first presentation: the scan and the
    /// bool are written in the same update, and the sheet's content closure is built from a view
    /// snapshot that doesn't have the scan yet, so `initialReceiptScan` arrives nil and the form
    /// opens blank. It works on every later attempt, which is exactly what "the first scan doesn't
    /// prefill" looked like. `.sheet(item:)` can't have that gap — the value that triggers the
    /// presentation is the value the content is built with.
    @State private var addSheet: AddSheetContext?
    /// Flipped by the "Scan Receipt" widget deep link.
    @State private var scanFromWidget = false
    @State private var showingReceiptSourceChooser = false
    @State private var showingRecurringView = false
    @State private var showingTravelsView = false
    @State private var showingSiriWidgetsGuide = false
    @State private var foregroundRefreshGate = ForegroundRefreshGate()

    /// One Add Transaction presentation, with whatever opened it.
    private struct AddSheetContext: Identifiable {
        let id = UUID()
        var draft: TransactionDraft?
        /// Set once AppToolbarModifier's "Scan receipt" button finishes its own capture+recognition
        /// flow (see ReceiptScanShortcut) — the sheet then opens already filled in.
        var scan: ReceiptScan?
        /// Set when the form was opened from inside a travel, so the expense lands in it.
        var travelId: UUID?
    }

    /// Bool facade over `addSheet`, for the screens that just want to open an empty form.
    /// Setting it true when the sheet is already up is a no-op rather than a payload-clearing
    /// reset.
    private var showingAddItemView: Binding<Bool> {
        Binding(
            get: { addSheet != nil },
            set: { isPresented in
                if isPresented {
                    if addSheet == nil { addSheet = AddSheetContext() }
                } else {
                    addSheet = nil
                }
            }
        )
    }
    @State private var viewModel: TransactionListViewModel
    @State private var dashboardViewModel: DashboardViewModel
    @State private var compassViewModel: CompassViewModel
    @State private var profileViewModel: ProfileViewModel
    @State private var dataChanged: DataChangedSignal
    /// Fixed-expense detection (#188): Plan shows the cards, Home the pending count (#190).
    @State private var committedSpending = CommittedSpendingModel()
    private let repo: TransactionActor
    private let materializationService: RecurrenceMaterializationService
    // Owned by AuthenticationWrapper (not MainTabView) so hideAmounts survives the
    // background→lock→foreground cycle: MainTabView itself is torn down and recreated
    // every time the PIN/biometric lock screen shows, which would otherwise reset it.
    private let appSettings: AppSettings
    /// Kept only to write `selectedTab` back on change — everything else comes from it up front,
    /// into this view's own `@State`, same as the other models below.
    private let shellModels: AppShellModels

    /// View models come from the shared `AppShellModels` rather than being built here, so the
    /// iPad shell binds to the very same instances (see AppShellModels).
    init(models: AppShellModels, appSettings: AppSettings) {
        repo = models.repo
        materializationService = models.materializationService
        self.appSettings = appSettings
        shellModels = models
        _selectedTab = State(wrappedValue: models.selectedTab)
        _viewModel = State(wrappedValue: models.transactions)
        _dashboardViewModel = State(wrappedValue: models.dashboard)
        _compassViewModel = State(wrappedValue: models.compass)
        _profileViewModel = State(wrappedValue: models.profile)
        _dataChanged = State(wrappedValue: models.dataChanged)
    }

    private func applyScan(_ scan: ReceiptScan) {
        addSheet = AddSheetContext(scan: scan)
    }

    /// "Scan Receipt" widget deep link — straight to the camera, no source dialog.
    private func consumePendingScan() {
        guard PendingTransactionIntent.shared.shouldScanReceipt,
              addSheet == nil, viewModel.transactionToEdit == nil else { return }
        PendingTransactionIntent.shared.shouldScanReceipt = false
        scanFromWidget = true
    }

    private func consumePendingAdd() {
        if PendingTransactionIntent.shared.consume(isEditSheetOpen: viewModel.transactionToEdit != nil)
            || PendingHabitAddStore.consume() {
            addSheet = AddSheetContext()
        }
    }

    private func consumeFeatureDiscoveryDestination() {
        guard let destination = featureDiscovery.consumeDestination() else { return }
        switch destination {
        case .activity:
            selectedTab = .activity
        case .insights:
            selectedTab = .insights
        case .home:
            selectedTab = .home
        case .budgets:
            selectedTab = .plan
        case .addTransaction:
            selectedTab = .home
            addSheet = AddSheetContext()
        case .travels:
            selectedTab = .activity
            showingTravelsView = true
        case .receiptScan:
            showingReceiptSourceChooser = true
        case .recurring:
            selectedTab = .plan
            showingRecurringView = true
        case .siriWidgetsGuide:
            showingSiriWidgetsGuide = true
        }
    }

    private func consumePendingHabitTemplate() {
        guard addSheet == nil, viewModel.transactionToEdit == nil else { return }
        guard let request = PendingHabitTemplateStore.consume() else { return }
        PendingTransactionIntent.shared.shouldReviewHabitTemplate = false
        selectedTab = .home
        addSheet = AddSheetContext(draft: request.transactionDraft)
    }

    private func consumePendingWidgetDestination() {
        switch pendingWidgetDestination {
        case "insights": selectedTab = .insights
        case "home": selectedTab = .home
        default: return
        }
        pendingWidgetDestination = ""
    }

    // Split in two so the modifier chain stays within the type-checker's time limit (#488).
    private var shell: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView(selection: $selectedTab) {
                Tab("Home", systemImage: selectedTab == .home ? "house.fill" : "house", value: .home) {
                    DashboardView(
                        showingAddItemView: showingAddItemView,
                        selectedTab: $selectedTab,
                        onScanned: applyScan,
                        pendingFixedExpenses: committedSpending.count
                    )
                        .payCycleAware { dashboardViewModel.load() }
                }
                Tab("Activity", systemImage: selectedTab == .activity ? "list.bullet.rectangle.fill" : "list.bullet.rectangle", value: .activity) {
                    ActivityView(
                        showingAddItemView: showingAddItemView,
                        onScanned: applyScan,
                        showingTravelsView: $showingTravelsView,
                        materializationService: materializationService
                    )
                        .payCycleAware { viewModel.load() }
                }
                Tab("Plan", systemImage: "calendar", value: .plan) {
                    PlanView(
                        compassViewModel: compassViewModel,
                        materializationService: materializationService,
                        showingAddItemView: showingAddItemView,
                        showingRecurringView: $showingRecurringView,
                        selectedTab: $selectedTab,
                        onScanned: applyScan,
                        committedSpending: committedSpending
                    )
                }
                Tab("Insights", systemImage: "chart.line.uptrend.xyaxis", value: .insights) {
                    CompassView(viewModel: compassViewModel, showingAddItemView: showingAddItemView, onScanned: applyScan)
                }
// Tab("Credit", systemImage: selectedTab == .credit ? "creditcard.fill" : "creditcard", value: .credit) {
//     CreditView(context: modelContext, showingAddItemView: showingAddItemView)
// }
            }
            .environment(\.symbolVariants, .none)
            .tint(Color.accentIndigo)
            .environment(viewModel)
            .environment(dashboardViewModel)
            .environment(profileViewModel)
            .environment(appSettings)
            .environment(dataChanged)
            .sheet(item: $addSheet) { context in
                NavigationStack {
                    EditAddTransactionView(
                        draft: context.draft,
                        repo: repo,
                        materializationService: materializationService,
                        initialReceiptScan: context.scan,
                        initialTravelId: context.travelId
                    )
                        .environment(dataChanged)
                        .environment(appSettings)
                }
                .presentationBackground { AppBackground() }
                .onDisappear {
                    // The draft and scan are the context's own, so dismissal clears them with it —
                    // no separate reset to keep in sync.
                    consumePendingHabitTemplate()
                }
            }
            .sheet(item: $viewModel.transactionToEdit) { item in
                NavigationStack {
                    EditAddTransactionView(item, repo: repo, materializationService: materializationService)
                        .environment(dataChanged)
                        .environment(appSettings)
                }
                .presentationBackground { AppBackground() }
            }
        }
        .overlay(alignment: .bottom) {
            if viewModel.showUndoBanner {
                UndoDeleteBanner(
                    message: viewModel.pendingUndoMessage,
                    progress: viewModel.deleteProgress,
                    onUndo: viewModel.undoPending
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 90)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: viewModel.showUndoBanner)
        .hideAmountsShortcut(appSettings)
        .receiptScanShortcut(isPresented: $scanFromWidget, directToCamera: true, onScanned: applyScan)
        .receiptScanShortcut(isPresented: $showingReceiptSourceChooser, onScanned: applyScan)
        .sheet(isPresented: $showingSiriWidgetsGuide) {
            NavigationStack {
                SiriWidgetsGuideView(
                    media: featureDiscovery.manifest.siriWidgetsGuideMedia,
                    mediaBaseURL: featureDiscovery.mediaBaseURL,
                    showsDoneButton: true
                )
            }
            .presentationBackground { AppBackground() }
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            if newTab == .activity {
                PerformanceAuditRecorder.event(
                    "Activity.tab.selected",
                    metadata: "from=\(String(describing: oldTab))"
                )
            }
            shellModels.selectedTab = newTab
        }
        .onChange(of: viewModel.pendingDeletion) { _, pending in
            if !pending.isEmpty { dashboardViewModel.optimisticRemove(ids: pending.map(\.id)) }
        }
        .onChange(of: viewModel.showUndoBanner) { _, isShowing in
            if !isShowing { dashboardViewModel.reload() }
        }
        // A travel's "Add expense" button: the travel sheet closes, then asks for a form
        // already tagged with it. Routed through the view model because the Add sheet is
        // owned here, several presentation levels above the button.
        .onChange(of: viewModel.addExpenseTravelId) { _, travelId in
            guard let travelId else { return }
            addSheet = AddSheetContext(travelId: travelId)
            viewModel.addExpenseTravelId = nil
        }
        // The catch-up card's "Add" for a missed day (#494): same route as a travel's expense.
        .onChange(of: dashboardViewModel.requestedAddDate) { _, day in
            guard let day else { return }
            addSheet = AddSheetContext(draft: CatchUpService.draft(for: day))
            dashboardViewModel.requestedAddDate = nil
        }
        .onChange(of: dataChanged.revision) { _, _ in
            PerformanceAuditRecorder.event("Shell.refreshFanOut", metadata: "shell=iPhone revision=\(dataChanged.revision)")
            dashboardViewModel.reload()
            viewModel.reload()
            compassViewModel.load()
            Task {
                await HabitSnapshotUpdater.refresh(using: repo)
                await repo.refreshSafeToSpendWidgetSnapshot()
            }
        }
        .onChange(of: appSettings.payCycleStartDay) { _, _ in
            // payCycleAware's load() is a no-op once loaded; the hero needs the new cycle now.
            dashboardViewModel.reload()
            Task { await repo.refreshSafeToSpendWidgetSnapshot() }
        }
        .onChange(of: appSettings.safeToSpendBufferPercent) { _, _ in
            dashboardViewModel.reload()
            Task { await repo.refreshSafeToSpendWidgetSnapshot() }
        }
        // ponytail: detection reruns on every data change from launch, not only on Plan visits —
        // see the cost note in CommittedSpendingModel.reload.
        .task(id: dataChanged.revision) {
            // A matched payment moves a rule's cursor: bump once so Plan and Home re-read it
            // (the second pass finds nothing new to match).
            if await committedSpending.reload(repo: repo) {
                dataChanged.bump()
            }
        }
        .onChange(of: baseCurrency) { _, _ in
            Task { await repo.refreshSafeToSpendWidgetSnapshot() }
        }
        .onChange(of: scenePhase) { _, phase in
            PerformanceAuditRecorder.event("Lifecycle.scenePhase", metadata: "phase=\(String(describing: phase))")
            if phase == .background {
                foregroundRefreshGate.recordBackground()
                PerformanceAuditRecorder.dump(reason: "scene.background")
                Task { await viewModel.commitPendingDeletion() }
            }
            if phase == .active,
               foregroundRefreshGate.consumeRefreshOnActivation(
                   revision: TransactionSnapshotRevision.shared.revision(for: repo.modelContainer)
               ) {
                // Data may have changed outside the UI (App Intent quick-add). The first
                // active phase is deliberately omitted: the bootstrap task already owns it.
                Task {
                    let measurement = PerformanceAuditRecorder.begin("Lifecycle.foreground.refresh")
                    await shellModels.prepareForForegroundReads()
                    // The fan-out reloads Home/Activity/Insights and also reaches revision-only
                    // observers (Plan, Recurring, fixed-expense matching).
                    dataChanged.bump()
                    let didMaterialize = (try? await materializationService.materialize(using: repo)) ?? false
                    await HabitSnapshotUpdater.refresh(using: repo)
                    await repo.refreshSafeToSpendWidgetSnapshot()
                    if didMaterialize { dataChanged.bump() }
                    PerformanceAuditRecorder.end(measurement)
                }
            }
            if phase == .active {
                consumePendingHabitTemplate()
                consumePendingAdd()
                consumePendingScan()
            }
            if phase == .active || phase == .background {
                // ponytail: in-memory check may lag a just-saved transaction by one
                // phase change; the next foreground/background pass corrects it
                let checkInStatus = DailyCheckInService.computeStatus(
                    transactions: viewModel.transactions,
                    noSpendDateKeys: DailyCheckInStore.noSpendDateKeys()
                )
                ReminderService.shared.reschedule(hasCompletedToday: checkInStatus.isComplete)
            }
        }
        .task {
            let measurement = PerformanceAuditRecorder.begin("Lifecycle.bootstrap")
            viewModel.onDataChanged = { dataChanged.bump() }
            compassViewModel.onDataChanged = { dataChanged.bump() }
            viewModel.load()  // ponytail: pre-warm Activity while user is on Home; isLoaded guard makes repeat a no-op
            // Let the user-facing Activity preload reach its first stable state before the
            // launch-only widget refreshes issue competing reads against the repository.
            await viewModel.loadTask?.value
            let repaired = (try? await repo.repairImportedCategoryNames()) ?? 0 > 0
            if repaired {
                viewModel.reload()
                await viewModel.loadTask?.value
                // Backups store only category names and restore relinks by name, so a pre-repair
                // backup would bring back unlinked old names. Restore always takes the newest:
                // make that the repaired data. Clearing the date also retries if iCloud is off now.
                appSettings.lastBackupDate = nil
                await BackupScheduler.runIfNeeded(repo: repo, settings: appSettings, backupService: BackupService())
            }
            let didMaterialize = (try? await materializationService.materialize(using: repo)) ?? false
            await HabitSnapshotUpdater.refresh(using: repo)
            await repo.refreshSafeToSpendWidgetSnapshot()
            if didMaterialize || repaired { dataChanged.bump() }
            consumePendingAdd()
            consumePendingScan()
            consumePendingHabitTemplate()
            consumePendingWidgetDestination()
            PerformanceAuditRecorder.end(measurement)
            await shellModels.bootstrapMaintenanceGate.finishInteractiveBootstrap()
        }
    }

    var body: some View {
        shell
        // #488: a payment is due from the start of its day, so the new day's rules are recorded
        // when the app is left open across midnight, not only on the next launch or foreground.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task {
                if (try? await materializationService.materialize(using: repo)) == true {
                    dataChanged.bump()
                }
            }
        }
        .onChange(of: PendingTransactionIntent.shared.shouldPresentAdd) { _, pending in
            if pending { consumePendingAdd() }
        }
        .onChange(of: PendingTransactionIntent.shared.shouldScanReceipt) { _, pending in
            if pending { consumePendingScan() }
        }
        .onChange(of: featureDiscovery.pendingDestination) { _, destination in
            if destination != nil { consumeFeatureDiscoveryDestination() }
        }
        .onChange(of: PendingTransactionIntent.shared.shouldReviewHabitTemplate) { _, pending in
            if PendingTransactionIntent.shared.consumeHabitTemplate(isSheetOpen: addSheet != nil), pending {
                consumePendingHabitTemplate()
            }
        }
        .onChange(of: pendingWidgetDestination) { _, destination in
            if !destination.isEmpty { consumePendingWidgetDestination() }
        }
    }
}

#Preview {
    let schema = Schema([TransactionModel.self, CategoryModel.self, CreditCardModel.self, GoalModel.self, TravelModel.self])
    let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
        SampleData.populateModelContext(container.mainContext)
        return MainTabView(models: AppShellModels(modelContainer: container), appSettings: AppSettings())
            .environment(FeatureDiscoveryCoordinator())
            .modelContainer(container)
    } catch {
        return Text("Failed to create preview container: \(error.localizedDescription)")
    }
}
