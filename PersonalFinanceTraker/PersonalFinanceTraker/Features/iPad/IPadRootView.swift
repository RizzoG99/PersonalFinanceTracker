//
//  IPadRootView.swift
//  PersonalFinanceTraker
//

import SwiftUI
import SwiftData

/// The iPad shell: a persistent sidebar instead of the iPhone's floating tab bar, and a single
/// shared inspector instead of a permanent detail column.
///
/// The inspector is the important choice here. A fixed third column sits empty whenever nothing
/// is selected, which is most of the time — `.inspector()` collapses instead, so the content
/// column gets the full width until there is actually something to show in it.
struct IPadRootView: View {
    @Environment(FeatureDiscoveryCoordinator.self) private var featureDiscovery
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let models: AppShellModels
    let appSettings: AppSettings

    /// Optional because that's the only `List(selection:)` shape iOS offers; nil is treated as
    /// Home rather than as an empty content column.
    @State private var section: IPadSection? = .home
    @State private var foregroundRefreshGate = ForegroundRefreshGate()
    @State private var showingAddItemView = false
    /// Set once the sidebar's "Scan receipt" button finishes its own capture+recognition flow
    /// (see ReceiptScanShortcut) — carried into the inspector's Add Transaction, which then
    /// opens already filled in.
    @State private var pendingReceiptScan: ReceiptScan?
    @State private var pendingTravelId: UUID?
    /// The catch-up card's "Add" (#494): a form dated to the missed day, in the inspector.
    @State private var pendingDraft: TransactionDraft?
    /// A trip's "Add expense", until the Travels sheet has gone.
    @State private var requestedTravelId: UUID?
    @State private var addFormID = UUID()
    @State private var showingScanDialog = false
    @State private var showingTravelsView = false
    @State private var showingSiriWidgetsGuide = false
    /// ProfileView takes this binding to drive its own sheet detents on iPhone. As a sidebar
    /// destination there is no sheet to size, so nothing observes it — it just satisfies the API.
    @State private var profileDetent: PresentationDetent = .large
    /// Widget links and the monthly recap notification (#193) — MainTabView reads the same key.
    @AppStorage("pending_widget_destination") private var pendingWidgetDestination = ""

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            content
        }
        .navigationSplitViewStyle(.balanced)
        // Shake never reached this shell before (only MainTabView had .onShake attached), and
        // shaking an iPad isn't a comfortable gesture anyway — issue #52.
        .hideAmountsShortcut(appSettings)
        .background { AppBackground() }
        // On iPhone these hang off AppToolbarModifier, which the iPad shell suppresses. Settings
        // is a sidebar destination here, so the import flow it starts needs a host that outlives
        // the section switch — this one.
        .sheet(isPresented: importFlowPresented) {
            IPadImportFlowView(viewModel: models.transactions)
        }
        .sheet(isPresented: $showingTravelsView, onDismiss: openPendingTravelExpense) {
            NavigationStack {
                TravelsView(materializationService: models.materializationService) { travelId in
                    requestedTravelId = travelId
                    showingTravelsView = false
                }
            }
            .presentationBackground { AppBackground() }
        }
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
        .alert("Import", isPresented: importErrorPresented) {
            Button("OK") { models.transactions.importError = nil }
        } message: {
            Text(models.transactions.importError ?? "")
        }
        // Same wiring MainTabView has: saving anywhere bumps the signal, and every shell has to
        // reload off it or the cards and lists keep showing pre-save data.
        // Both feed Safe to Spend (#190): the hero and the widget re-read them.
        .onChange(of: appSettings.payCycleStartDay) { _, _ in
            models.dashboard.reload()
            Task { await models.repo.refreshSafeToSpendWidgetSnapshot() }
        }
        .onChange(of: appSettings.safeToSpendBufferPercent) { _, _ in
            models.dashboard.reload()
            Task { await models.repo.refreshSafeToSpendWidgetSnapshot() }
        }
        .onChange(of: inspectorShowsOther) { _, other in
            if other { models.dashboard.showingCycleForecast = false }
        }
        .onChange(of: section) { _, _ in models.dashboard.showingCycleForecast = false }
        .onChange(of: models.dashboard.requestedAddDate) { _, day in
            guard let day else { return }
            models.dashboard.requestedAddDate = nil
            pendingDraft = CatchUpService.draft(for: day)
            pendingReceiptScan = nil
            pendingTravelId = nil
            addFormID = UUID()
            showingAddItemView = true
        }
        .onChange(of: models.dataChanged.revision) { _, _ in
            PerformanceAuditRecorder.event("Shell.refreshFanOut", metadata: "shell=iPad revision=\(models.dataChanged.revision)")
            models.dashboard.reload()
            models.transactions.reload()
            Task {
                await models.compass.reloadData()
                await HabitSnapshotUpdater.refresh(using: models.repo)
                await models.repo.refreshSafeToSpendWidgetSnapshot()
            }
        }
        .task {
            let measurement = PerformanceAuditRecorder.begin("Lifecycle.bootstrap", metadata: "shell=iPad")
            models.transactions.onDataChanged = { models.dataChanged.bump() }
            models.compass.onDataChanged = { models.dataChanged.bump() }
            models.transactions.load()
            await models.transactions.loadTask?.value
            let repaired = (try? await models.repo.repairImportedCategoryNames()) ?? 0 > 0
            if repaired {
                models.transactions.reload()
                await models.transactions.loadTask?.value
                // Same as MainTabView: make the newest backup (the one restore uses) the repaired data.
                appSettings.lastBackupDate = nil
                await BackupScheduler.runIfNeeded(repo: models.repo, settings: appSettings, backupService: BackupService())
            }
            let didMaterialize = (try? await models.materializationService.materialize(using: models.repo)) ?? false
            await HabitSnapshotUpdater.refresh(using: models.repo)
            await models.repo.refreshSafeToSpendWidgetSnapshot()
            if didMaterialize || repaired { models.dataChanged.bump() }
            consumeFeatureDiscoveryDestination()
            consumePendingWidgetDestination()
            PerformanceAuditRecorder.end(measurement)
            await models.bootstrapMaintenanceGate.finishInteractiveBootstrap()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { foregroundRefreshGate.recordBackground() }
            guard phase == .active,
                  foregroundRefreshGate.consumeRefreshOnActivation(
                      revision: TransactionSnapshotRevision.shared.revision(for: models.repo.modelContainer)
                  ) else { return }
            Task {
                let measurement = PerformanceAuditRecorder.begin("Lifecycle.foreground.refresh", metadata: "shell=iPad")
                await models.prepareForForegroundReads()
                // The fan-out reloads every pane and refreshes the habit/widget snapshots.
                models.dataChanged.bump()
                let didMaterialize = (try? await models.materializationService.materialize(using: models.repo)) ?? false
                if didMaterialize { models.dataChanged.bump() }
                PerformanceAuditRecorder.end(measurement)
            }
        }
        // #488: a payment is due from the start of its day, so the new day's rules are recorded
        // when the app is left open across midnight, not only on the next launch or foreground.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task {
                if (try? await models.materializationService.materialize(using: models.repo)) == true {
                    models.dataChanged.bump()
                }
            }
        }
        .onChange(of: featureDiscovery.pendingDestination) { _, destination in
            if destination != nil { consumeFeatureDiscoveryDestination() }
        }
        .onChange(of: pendingWidgetDestination) { _, destination in
            if !destination.isEmpty { consumePendingWidgetDestination() }
        }
        // Outermost, and it has to stay that way: a .sheet or .inspector attached further out than
        // these would present its content outside this environment, and anything reading
        // TransactionListViewModel / DataChangedSignal from it traps at runtime. That's exactly
        // how the import flow crashed on Continue.
        .environment(models.transactions)
        .environment(models.dashboard)
        .environment(models.profile)
        .environment(models.dataChanged)
        .environment(appSettings)
        .tint(Color.accentIndigo)
    }

    private var importFlowPresented: Binding<Bool> {
        Binding(
            get: { models.transactions.showingImportFlow },
            set: { models.transactions.showingImportFlow = $0 }
        )
    }

    private var importErrorPresented: Binding<Bool> {
        Binding(
            get: { models.transactions.importError != nil },
            set: { if !$0 { models.transactions.importError = nil } }
        )
    }

    /// Each "Add expense" is used once and gets its own form, also over one already open:
    /// the old form would keep its draft and drop the trip (#478).
    private func openPendingTravelExpense() {
        guard let travelId = requestedTravelId else { return }
        requestedTravelId = nil
        pendingTravelId = travelId
        pendingReceiptScan = nil
        addFormID = UUID()
        showingAddItemView = true
    }

    private func consumePendingWidgetDestination() {
        switch pendingWidgetDestination {
        case "insights": section = .insights
        case "home": section = .home
        default: return
        }
        pendingWidgetDestination = ""
    }

    private func consumeFeatureDiscoveryDestination() {
        guard let destination = featureDiscovery.consumeDestination() else { return }
        switch destination {
        case .activity:
            section = .activity
        case .insights:
            section = .insights
        case .home:
            section = .home
        case .budgets:
            section = .budgets
        case .addTransaction:
            section = .home
            showingAddItemView = true
        case .travels:
            section = .activity
            showingTravelsView = true
        case .receiptScan:
            showingScanDialog = true
        case .recurring:
            section = .recurring
        case .siriWidgetsGuide:
            showingSiriWidgetsGuide = true
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $section) {
            ForEach(IPadSection.Group.allCases) { group in
                Section {
                    ForEach(group.sections) { item in
                        sidebarLabel(item)
                            .tag(item)
                    }
                } header: {
                    if let title = group.title { Text(title) }
                }
            }
            Section {
                // A plain row like the others, so it scales and wraps with Dynamic Type (#219).
                sidebarLabel(.settings)
                    .badge(featureDiscovery.hasUnseenRelease ? Text("New") : nil)
                    .tag(IPadSection.settings)
            }
        }
        // No navigation title (#219): the bar can't scale it, so once the column widens at
        // accessibility sizes the audit flags it as clipped on every screen.
        // At accessibility sizes a 320 pt column broke every row title mid-word ("Hom/e"), so it widens.
        .navigationSplitViewColumnWidth(
            min: 200,
            ideal: dynamicTypeSize.isAccessibilitySize ? 420 : 260,
            max: dynamicTypeSize.isAccessibilitySize ? 420 : 320
        )
        .scrollContentBackground(.hidden)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Scan receipt", systemImage: "doc.text.viewfinder") {
                    showingScanDialog = true
                }
                .accessibilityHint("Fill a new transaction from a photo of a receipt")
                // Attached directly to this button, not further up the shell — anchoring the
                // confirmationDialog higher up floated it to a wrong, off-center position on
                // iOS 26 (same fix as AppToolbarModifier's iPhone button).
                .receiptScanShortcut(isPresented: $showingScanDialog) { scan in
                    pendingReceiptScan = scan
                    showingAddItemView = true
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add transaction", systemImage: "plus") {
                    showingAddItemView = true
                }
                .keyboardShortcut("n")
            }
        }
        .keyboardAction(",", title: "Settings") { section = .settings }
    }

    /// Title only at accessibility sizes, so the text gets the icon's width too (#219). Still a
    /// `Label`: bare `Text` rows made the audit report clipped text it couldn't attribute.
    @ViewBuilder
    private func sidebarLabel(_ item: IPadSection) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            Label(item.title, systemImage: item.systemImage)
                .labelStyle(.titleOnly)
        } else {
            Label(item.title, systemImage: item.systemImage)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        Group {
            switch section ?? .home {
            case .home:
                IPadDashboardGrid(showingAddItemView: $showingAddItemView) { section = .recurring }
            case .activity:
                IPadLedgerTable(
                    materializationService: models.materializationService,
                    showingAddItemView: $showingAddItemView,
                    showingTravelsView: $showingTravelsView
                )
            case .goals:
                IPadGoalsView(viewModel: models.compass)
            case .recurring:
                IPadRecurringSection(materializationService: models.materializationService)
            case .budgets:
                NavigationStack {
                    BudgetsView()
                        .appBackground()
                }
            case .insights:
                CompassView(viewModel: models.compass, showingAddItemView: $showingAddItemView)
            case .healthScore:
                IPadHealthScoreView(viewModel: models.compass)
            case .settings:
                NavigationStack {
                    ProfileView(viewModel: models.profile, selectedDetent: $profileDetent, isHostedAsSheet: false)
                        .navigationTitle("Settings")
                        .appBackground()
                }
            }
        }
        // On the detail column, not the sidebar, so it stays reachable even when the sidebar is
        // collapsed (compact width / user-collapsed) — issue #52's "always-visible CTA" ask.
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HideAmountsButton()
            }
        }
        // On the detail column, not on the NavigationSplitView (#358): attached to the split, a
        // closed inspector still had its column reserved on the second launch after install, so
        // the whole split was laid out at 448 pt of 834 and sometimes stayed there.
        .inspector(isPresented: inspectorPresented) {
            IPadInspector(
                models: models,
                showingAddItemView: $showingAddItemView,
                pendingReceiptScan: pendingReceiptScan,
                pendingTravelId: pendingTravelId,
                pendingDraft: pendingDraft
            )
                .id(addFormID)
                .inspectorColumnWidth(min: 320, ideal: 400, max: 560)
        }
    }

    // MARK: - Inspector presentation

    /// Derived from the selection state the view models already own, rather than a separate
    /// `@State` flag that could fall out of sync with them. Setting it false clears whatever
    /// was selected, which is what the inspector's own dismiss control expects to happen.
    private var inspectorPresented: Binding<Bool> {
        Binding(
            get: {
                showingAddItemView
                    || models.transactions.transactionToEdit != nil
                    || models.compass.showingAddGoal
                    || models.compass.goalEditDraft != nil
                    || models.compass.selectedGoal != nil
                    || (models.dashboard.showingCycleForecast && models.dashboard.cycleSummary != nil)
            },
            set: { presented in
                guard !presented else { return }
                showingAddItemView = false
                pendingReceiptScan = nil
                pendingTravelId = nil
                pendingDraft = nil
                models.transactions.transactionToEdit = nil
                models.compass.showingAddGoal = false
                models.compass.goalEditDraft = nil
                models.compass.goalEditId = nil
                models.compass.selectedGoal = nil
                models.dashboard.showingCycleForecast = false
            }
        )
    }

    /// Anything other than the forecast taking the inspector replaces it for good — otherwise
    /// closing a transaction would bring back a forecast the user had already moved past.
    private var inspectorShowsOther: Bool {
        showingAddItemView
            || models.transactions.transactionToEdit != nil
            || models.compass.showingAddGoal
            || models.compass.goalEditDraft != nil
            || models.compass.selectedGoal != nil
    }
}
