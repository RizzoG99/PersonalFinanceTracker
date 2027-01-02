import SwiftUI
import UniformTypeIdentifiers
import SwiftData

enum ProfileRoute: Hashable {
    case categories, scanCategories, changePIN, siriWidgetsGuide, aiSummary, openingBalance
}

struct ProfileView: View {
    @Bindable var viewModel: ProfileViewModel
    @Binding var selectedDetent: PresentationDetent
    /// Controls whether the close (✕) button is shown in the top-right. On iPhone the profile
    /// opens as a sheet and needs a dismiss affordance; on iPad it is a sidebar destination with
    /// standard navigation UI, so the button is unnecessary and confusing.
    var isHostedAsSheet: Bool = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.verticalSizeClass) private var vSizeClass
    @Environment(TransactionListViewModel.self) private var transactionViewModel: TransactionListViewModel
    @Environment(DataChangedSignal.self) private var dataChanged
    @Environment(AppSettings.self) private var appSettings
    @Environment(FeatureDiscoveryCoordinator.self) private var featureDiscovery
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var showingFileImporter = false
    @State private var showingDeleteConfirmation = false
    @State private var showingPINConfirmation = false
    @State private var showingDeleteSuccess = false
    @State private var deleteErrorMessage: String?
    @State private var backupErrorMessage: String?
    @State private var restoreErrorMessage: String?
    @State private var isRestoring = false
    @State private var showingRestoreSuccess = false
    @State private var shareRequest: TransactionsShareRequest?
    @State private var isPreparingExport = false
    @State private var exportErrorMessage: String?
    @State private var route: ProfileRoute?
    @State private var showingRestoreConfirmation = false
    private let pinService = PINService()
    private let authService = BiometricAuthService()
    private let backupService = BackupService()
    private let exportFileWriter = TransactionsExportFileWriter()

    /// `newestBackup()` (not `appSettings.lastBackupDate`, which is a device-local
    /// UserDefaults value) is the source of truth for whether a backup exists — it reads the
    /// shared iCloud container, so a backup made on another device is recognized here too.
    private var hasAnyBackup: Bool {
        backupService.newestBackup() != nil
    }

    @ViewBuilder
    private var backupStatusLabel: some View {
        if let lastBackupDate = appSettings.lastBackupDate {
            let formatter = RelativeDateTimeFormatter()
            Label {
                Text("Last backup: \(formatter.localizedString(for: lastBackupDate, relativeTo: .now))")
            } icon: {
                Image(systemName: "checkmark.icloud")
            }
        } else if hasAnyBackup {
            Label("Backed up to iCloud", systemImage: "checkmark.icloud")
        } else {
            Label("Not backed up", systemImage: "exclamationmark.icloud")
        }
    }

    private func runManualBackup() async {
        let transactions = (try? await transactionViewModel.repo.fetchAll()) ?? []
        let rules = (try? await transactionViewModel.repo.fetchAllRecurrenceRules()) ?? []
        let travels = (try? await transactionViewModel.repo.fetchTravels()) ?? []
        do {
            try backupService.writeBackup(transactions: transactions, recurrenceRules: rules, travels: travels)
            appSettings.lastBackupDate = .now
        } catch BackupService.BackupError.emptyStore {
            backupErrorMessage = "No transactions to back up yet."
        } catch BackupService.BackupError.iCloudUnavailable {
            backupErrorMessage = "iCloud Drive is not available. Enable it in Settings to back up your data."
        } catch {
            backupErrorMessage = "Backup failed: \(error.localizedDescription)"
        }
    }

    private func prepareExport(_ format: TransactionsExportFormat) async {
        guard !isPreparingExport else { return }
        isPreparingExport = true
        exportErrorMessage = nil
        defer { isPreparingExport = false }

        do {
            let transactions = try await transactionViewModel.repo.fetchAll()
            let url = try await exportFileWriter.write(transactions: transactions, format: format)
            shareRequest = TransactionsShareRequest(fileURL: url)
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }

    private var personalInfoSection: some View {
        Section {
            ProfilePersonalInfoSection(fullName: $viewModel.fullName)
        }
        .appFormSectionBackground()
    }

    private var currencySection: some View {
        Section {
            ProfileCurrencySection()
        }
        .appFormSectionBackground()
    }

    private var appearanceSection: some View {
        Section {
            ProfileAppearanceSection()
        }
        .appFormSectionBackground()
    }

    private var payCycleSection: some View {
        Section {
            ProfilePayCycleSection()
        }
        .appFormSectionBackground()
    }

    private var balanceSection: some View {
        Section {
            ProfileBalanceSection(selectedDetent: $selectedDetent, route: $route)
        }
        .appFormSectionBackground()
    }

    private var reminderSection: some View {
        Section {
            ProfileReminderSection()
        }
        .appFormSectionBackground()
    }

    private var categoriesSection: some View {
        Section {
            ProfileCategoriesSection(selectedDetent: $selectedDetent, route: $route)
        }
        .appFormSectionBackground()
    }

    /// The policy is published in Italian and English; any other language gets the English one.
    static func privacyPolicyURL(for locale: Locale) -> URL? {
        let isItalian = locale.language.languageCode?.identifier == "it"
        return URL(string: "https://pft.gabrielerizzo.dev/privacy" + (isItalian ? "" : "/en"))
    }

    private var securitySection: some View {
        Section {
            ProfileSecuritySection(viewModel: viewModel, selectedDetent: $selectedDetent, route: $route)
            if let privacyPolicyURL = Self.privacyPolicyURL(for: locale) {
                Link(destination: privacyPolicyURL) {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                .accessibilityIdentifier("settings.privacyPolicy")
            }
        }
        .appFormSectionBackground()
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.textDim)
            .padding(.horizontal, 4)
    }

    private var dataSection: some View {
        Section {
            dataSectionContent
        } header: {
            sectionHeader("DATA")
        }
        .appFormSectionBackground()
    }

    // Kept out of the `navigationDestination` closure: inline, the compiler timed out
    // type-checking it on slower machines (CI runner).
    @ViewBuilder
    private func destination(for route: ProfileRoute) -> some View {
        switch route {
        case .categories:
            CategorySettingsView(onPersistedCategoryChange: {
                Task {
                    await transactionViewModel.repo.invalidateTransactionSnapshotCache()
                    dataChanged.bump()
                }
            })
        case .scanCategories: ReceiptCategoryMappingView()
        case .changePIN:
            PINSetupView(
                viewModel: PINSetupViewModel(pinService: pinService, authService: authService, isChangeMode: true)
            )
        case .siriWidgetsGuide:
            SiriWidgetsGuideView(
                media: featureDiscovery.manifest.siriWidgetsGuideMedia,
                mediaBaseURL: featureDiscovery.mediaBaseURL
            )
        case .aiSummary:
            AISummaryView(repo: transactionViewModel.repo)
        case .openingBalance: OpeningBalanceSheet(showsCancel: false)
        }
    }

    private var discoverSection: some View {
        Section {
            Button {
                featureDiscovery.showTour()
            } label: {
                Label("Explore the App", systemImage: "sparkles")
            }

            Button {
                let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
                featureDiscovery.showWhatsNew(appVersion: appVersion)
            } label: {
                HStack {
                    Label("What's New", systemImage: "gift")
                    Spacer()
                    if featureDiscovery.hasUnseenRelease {
                        NewContentBadge()
                    }
                }
            }

            Button {
                route = .siriWidgetsGuide
            } label: {
                Label(SiriWidgetsGuideCopy.localized(for: locale).navigationTitle, systemImage: "waveform")
            }
        } header: {
            sectionHeader("DISCOVER")
        }
        .appFormSectionBackground()
    }

    @ViewBuilder
    private var dataSectionContent: some View {
        Button {
            showingFileImporter = true
        } label: {
            importButtonLabel
        }
        .disabled(transactionViewModel.isLoadingImportFile)
        .accessibilityLabel(transactionViewModel.isLoadingImportFile ? "Reading file…" : "Import Transactions")
        .accessibilityValue("CSV or Excel")

        Menu {
            Button("CSV", systemImage: "tablecells") {
                Task { await prepareExport(.csv) }
            }

            Button("Excel", systemImage: "tablecells.badge.ellipsis") {
                Task { await prepareExport(.xlsx) }
            }
        } label: {
            exportButtonLabel
        }
        .disabled(isPreparingExport)
        .accessibilityLabel(isPreparingExport ? "Preparing export…" : "Export Transactions")
        .accessibilityValue("CSV or Excel")
        .background {
            TransactionsSharePresenter(request: $shareRequest)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }

        Button {
            selectedDetent = .large
            route = .aiSummary
        } label: {
            Label("Summary for AI", systemImage: "doc.text.magnifyingglass")
        }

        VStack(alignment: .leading, spacing: 6) {
            backupStatusLabel
                .foregroundStyle(hasAnyBackup ? .textDim : .negative)

            if !hasAnyBackup {
                Text("Enable iCloud Drive to protect your data if the app is deleted.")
                    .font(.caption)
                    .foregroundStyle(.textDim)
            }

            Button("Back Up Now") {
                Task { await runManualBackup() }
            }
            .secondaryButtonStyle()
            .controlSize(.small)
        }
        .padding(.vertical, 4)

        Button {
            showingRestoreConfirmation = true
        } label: {
            restoreButtonLabel
        }
        .disabled(!hasAnyBackup || isRestoring)

        Button(role: .destructive) {
            showingDeleteConfirmation = true
        } label: {
            Label("Delete All Data", systemImage: "trash")
                .foregroundStyle(.negative)
        }
    }

    @ViewBuilder
    private var importButtonLabel: some View {
        if transactionViewModel.isLoadingImportFile {
            dataTransferProgressLabel("Reading file…")
        } else {
            dataTransferLabel("Import Transactions", systemImage: "square.and.arrow.down")
        }
    }

    @ViewBuilder
    private var exportButtonLabel: some View {
        if isPreparingExport {
            dataTransferProgressLabel("Preparing export…")
        } else {
            dataTransferLabel("Export Transactions", systemImage: "square.and.arrow.up")
        }
    }

    private func dataTransferLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                Text("CSV or Excel")
                    .foregroundStyle(.textDim)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: systemImage)
                Text("CSV or Excel")
                    .font(.caption)
                    .foregroundStyle(.textDim)
            }
        }
    }

    private func dataTransferProgressLabel(_ title: LocalizedStringKey) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Label {
                    Text(title)
                } icon: {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                Text("CSV or Excel")
                    .foregroundStyle(.textDim)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text(title)
                } icon: {
                    ProgressView()
                        .controlSize(.small)
                }
                Text("CSV or Excel")
                    .font(.caption)
                    .foregroundStyle(.textDim)
            }
        }
    }

    @ViewBuilder
    private var restoreButtonLabel: some View {
        if isRestoring {
            HStack {
                ProgressView()
                    .controlSize(.small)
                Text("Restoring…")
            }
        } else {
            Label("Restore from Backup", systemImage: "arrow.clockwise.icloud")
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Dropped in landscape: it's ~140pt of avatar and a name that the nav title already
                // states, and with the keyboard up it left one visible form row.
                if vSizeClass != .compact {
                    ProfileHeader(displayName: viewModel.displayName, memberSince: viewModel.memberSince)
                }
                // ponytail: readableWidth caps form width on iPad to improve scanability (HIG
                // readable-content guidance). iPhone portrait is ~390pt, well under 640.
                Form {
                    personalInfoSection
                    currencySection
                    appearanceSection
                    payCycleSection
                    balanceSection
                    reminderSection
                    categoriesSection
                    dataSection
                    securitySection
                    discoverSection
                }
                .appFormBackground()
                .navigationDestination(item: $route) { destination(for: $0) }
            }
            .readableWidth()
            .padding(.top, 24)
            .appBackground()
            .navigationTitle("Settings")
            .onAppear {
                viewModel.refresh()
                viewModel.checkBiometrics()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isHostedAsSheet {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.textMid)
                                .padding(8)
                        }
                        .accessibilityLabel("Close")
                        // SwiftUI can retain toolbar content across an appearance change. Give
                        // this color-sensitive control a new identity so its semantic color is
                        // resolved again as soon as Settings switches themes.
                        .id(colorScheme)
                    }
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText, UTType(filenameExtension: "xlsx")!]
            ) { result in
                switch result {
                case .success(let url):
                    dismiss()
                    if url.pathExtension.lowercased() == "xlsx" {
                        transactionViewModel.loadExcelFile(from: url)
                    } else {
                        transactionViewModel.loadCSVFile(from: url)
                    }
                case .failure(let error):
                    transactionViewModel.importError = error.localizedDescription
                }
            }
            .alert("Restore from Backup?", isPresented: $showingRestoreConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Restore", role: .destructive) {
                    Task {
                        isRestoring = true
                        defer { isRestoring = false }
                        do {
                            try await RestoreService.restoreLatest(repo: transactionViewModel.repo, backupService: backupService)
                            dataChanged.bump()
                            showingRestoreSuccess = true
                        } catch BackupService.BackupError.decryptionFailed {
                            restoreErrorMessage = "Backup can't be decrypted. Make sure iCloud Keychain is enabled on this device."
                        } catch {
                            restoreErrorMessage = error.localizedDescription
                        }
                    }
                }
            } message: {
                Text("This replaces all current data with your last backup. This cannot be undone.")
            }
            .alert("Delete All Data?", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    if pinService.isPINSet() {
                        showingPINConfirmation = true
                    } else {
                        performWipe()
                    }
                }
            } message: {
                Text("This will permanently erase every transaction, category, credit card, and goal. This cannot be undone.")
            }
            .sheet(isPresented: $showingPINConfirmation) {
                PINConfirmationView(
                    viewModel: PINConfirmationViewModel(pinService: pinService) {
                        showingPINConfirmation = false
                        performWipe()
                    },
                    onCancel: { showingPINConfirmation = false }
                )
            }
            .alert("All Data Deleted", isPresented: $showingDeleteSuccess) {
                Button("OK") { dismiss() }
            }
            .alert(
                "Delete Failed",
                isPresented: Binding(
                    get: { deleteErrorMessage != nil },
                    set: { if !$0 { deleteErrorMessage = nil } }
                )
            ) {
                Button("OK") { deleteErrorMessage = nil }
            } message: {
                Text(deleteErrorMessage ?? "")
            }
            .alert(
                "Backup Failed",
                isPresented: Binding(
                    get: { backupErrorMessage != nil },
                    set: { if !$0 { backupErrorMessage = nil } }
                )
            ) {
                Button("OK") { backupErrorMessage = nil }
            } message: {
                Text(backupErrorMessage ?? "")
            }
            .alert("Restore Complete", isPresented: $showingRestoreSuccess) {
                Button("OK") {}
            } message: {
                Text("Your data has been restored from the last backup.")
            }
            .alert(
                "Restore Failed",
                isPresented: Binding(
                    get: { restoreErrorMessage != nil },
                    set: { if !$0 { restoreErrorMessage = nil } }
                )
            ) {
                Button("OK") { restoreErrorMessage = nil }
            } message: {
                Text(restoreErrorMessage ?? "")
            }
            .alert(
                "Export Failed",
                isPresented: Binding(
                    get: { exportErrorMessage != nil },
                    set: { if !$0 { exportErrorMessage = nil } }
                )
            ) {
                Button("OK") { exportErrorMessage = nil }
            } message: {
                Text(exportErrorMessage ?? "")
            }
        }
    }

    private func performWipe() {
        do {
            try DataWipeService.wipeAllData(context: modelContext)
            // Through the instance, so Home drops the balance now, not on next launch.
            appSettings.openingBalance = nil
            // Categories are core app data (needed to add a transaction), not sample
            // data — reseed immediately so the user isn't stuck until next launch.
            for category in SampleData.createSampleCategories() {
                modelContext.insert(category)
            }
            try modelContext.save()
            // This is one of the few legacy paths that writes directly through the main
            // context. Clear the repository's immutable snapshot cache before asking the
            // view models to reload, otherwise a just-wiped store could briefly show old rows.
            Task {
                await transactionViewModel.repo.invalidateTransactionSnapshotCache()
                dataChanged.bump()
            }
            showingDeleteSuccess = true
        } catch {
            deleteErrorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ProfileView(viewModel: ProfileViewModel(), selectedDetent: .constant(.large))
        .environment(FeatureDiscoveryCoordinator())
}
