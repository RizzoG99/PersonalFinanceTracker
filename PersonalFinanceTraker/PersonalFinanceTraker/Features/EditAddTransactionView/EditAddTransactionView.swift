//
//  TransactionView.swift
//  PersonalFinanceTraker
//
//  Created by Gabriele Rizzo on 03/09/25.
//

import SwiftUI
import SwiftData
import PhotosUI
import TipKit
import UIKit
import AVFoundation

private enum PendingRecurrenceAction {
    case save(TransactionInput)
    case delete
}

private enum RecurrenceEditScope {
    case thisOnly
    case thisAndFuture
}

struct EditAddTransactionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DataChangedSignal.self) private var dataChanged
    @State private var viewModel: EditAddTransactionViewModel
    @State private var pendingRecurrenceAction: PendingRecurrenceAction?
    @State private var showingDeleteConfirmation = false
    @State private var refocusToken = 0
    @State private var savedCount = 0
    @State private var showSavedToast = false
    @State private var savedMessage = ""
    @State private var didFocusOnAmount = false
    @State private var toastTask: Task<Void, Never>?
    /// Keeps a second tap on Save from running a second rule save.
    @State private var isSavingRule = false
    /// Due dates waiting for the answer to "record past dates too?" (#471).
    @State private var pastDatesToConfirm: [Date]?
    private let materializationService: RecurrenceMaterializationService

    // MARK: - Receipt scan
    @State private var showingReceiptSourceDialog = false
    @State private var showingDocumentScanner = false
    @State private var showingPhotoPicker = false
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var isProcessingReceiptScan = false
    @State private var receiptScanErrorMessage: String?
    @State private var showingCameraPermissionAlert = false
    /// Set from `initialReceiptScan` and consumed once in `.onAppear` — lets the shell-level
    /// "Scan receipt" shortcut (ReceiptScanShortcut, run from Dashboard/Activity/Insights before
    /// this sheet even opens) hand off an already-parsed scan instead of this view driving its
    /// own capture. See ReceiptScanShortcut's header comment for why capture never starts here.
    @State private var pendingInitialScan: ReceiptScan?

    init(
        _ snapshot: TransactionSnapshot? = nil,
        draft: TransactionDraft? = nil,
        repo: any ITransactionRepository,
        materializationService: RecurrenceMaterializationService,
        // Lets RecurringView's "+" open this sheet with Repeat already on, matching the
        // context the user tapped it from. Add-mode only in practice — nothing sets this
        // alongside `snapshot`.
        presetRecurring: Bool = false,
        // Set when the "Scan receipt" shortcut next to "+ Add" already ran capture + recognition
        // before this sheet opened. Applied once in .onAppear, same tail as a scan started from
        // this sheet's own toolbar button.
        initialReceiptScan: ReceiptScan? = nil,
        // Set when the form was opened from inside a travel, so the new expense is already
        // tagged with it. Add-mode only — when editing, the transaction's own travel wins.
        initialTravelId: UUID? = nil
    ) {
        let vm = EditAddTransactionViewModel(editingItem: snapshot, draft: draft, repo: repo, hasPendingReceiptScan: initialReceiptScan != nil)
        if presetRecurring { vm.isRecurring = true }
        if snapshot == nil { vm.selectedTravelId = initialTravelId }
        _viewModel = State(wrappedValue: vm)
        self.materializationService = materializationService
        _pendingInitialScan = State(wrappedValue: initialReceiptScan)
    }

    /// RecurringView's row tap (#152): edits the rule itself rather than a transaction, since a
    /// rule with no materialized occurrence has no transaction to hand this sheet.
    init(
        rule: RecurrenceRuleSnapshot,
        repo: any ITransactionRepository,
        materializationService: RecurrenceMaterializationService
    ) {
        _viewModel = State(wrappedValue: EditAddTransactionViewModel(editingRule: rule, repo: repo))
        self.materializationService = materializationService
        _pendingInitialScan = State(wrappedValue: nil)
    }

    var body: some View {
        TransactionFormView(viewModel: viewModel, focusTrigger: refocusToken)
        .readableWidth()
        .sensoryFeedback(.success, trigger: savedCount)
        .overlay(alignment: .top) {
            if showSavedToast {
                ToastBanner(icon: "checkmark.circle.fill", message: savedMessage) {
                    EmptyView()
                }
                .accessibilityElement(children: .combine)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: showSavedToast)
        // One word: beside Cancel, the scan button and the confirm button, "New Transaction" was
        // clipped on iPhone even at the default text size (#273). The form below says the rest.
        .navigationTitle(
            viewModel.editingRule != nil || viewModel.editingItem != nil ? "Edit" : "Add"
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // No other dismissal affordance exists on this sheet besides swipe-down — give it an
            // explicit, discoverable exit (Nielsen: user control and freedom).
            // Icon only (#273): a toolbar word doesn't scale with Dynamic Type, and it competes
            // with the title for room. The title is still the VoiceOver label.
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
            }
            // Lives in the nav bar (not a pinned button above the keyboard) so it's never in a
            // fight with the keyboard's own accessory bar for screen space — same pattern as
            // Notes/Reminders. Used to be landscape-only; the portrait pinned-bar alternative was
            // tried and rejected (kept getting covered by, or visually clashing with, the
            // keyboard toolbar), so this is now unconditional.
            // Add mode only — scanning a receipt into an existing transaction's already-populated
            // form has murkier overwrite semantics, so it's out of scope for v1. Hidden for
            // Transfer too: a receipt is never a transfer between the user's own goals. Also
            // hidden in rule-edit mode: there's no receipt for a recurring rule's template.
            if viewModel.editingItem == nil && viewModel.editingRule == nil && viewModel.transactionType != .transfer {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        openReceiptSourceDialog()
                    } label: {
                        // `camera.viewfinder` is a wide, asymmetric glyph that reads as squeezed
                        // inside a lone .topBarTrailing item's glass capsule — every other icon-only
                        // nav button in the app (eye, checkmark, trash) is roughly square. This is
                        // the same symbol Notes/Files use for their own document-scan button.
                        Image(systemName: "doc.text.viewfinder")
                    }
                    .accessibilityLabel("Scan receipt")
                    .accessibilityHint("Fill this transaction from a photo of a receipt")
                    // A real nav-bar button, unlike the keyboard-bar controls in
                    // TransactionFormTips.swift — .popoverTip() anchors from it directly, no
                    // pinned-card workaround needed.
                    .popoverTip(ScanReceiptTip())
                    .tipViewStyle(AppTipViewStyle())
                    .confirmationDialog(
                        "Scan Receipt",
                        isPresented: $showingReceiptSourceDialog,
                        titleVisibility: .visible
                    ) {
                        // Camera access is checked before presenting the viewfinder, so a denied
                        // permission produces an alert the user can act on rather than a screen
                        // that simply never shows a live feed.
                        Button("Take Photo") { requestCameraAccessThenScan() }
                        // No permission needed: PhotosPicker runs out-of-process.
                        Button("Choose Photo") { showingPhotoPicker = true }
                        Button("Cancel", role: .cancel) {}
                    }
                    .alert(
                        "Camera Access Needed",
                        isPresented: $showingCameraPermissionAlert
                    ) {
                        Button("Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Allow camera access in Settings to scan a receipt, or choose a photo from your library instead.")
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    saveTransaction()
                } label: {
                    Image(systemName: "checkmark")
                }
                .accessibilityLabel(viewModel.editingItem == nil && viewModel.editingRule == nil ? "Add Transaction" : "Update Transaction")
                // Edit mode: nothing to save until the user changes something. Add mode and
                // rule-edit mode are unaffected — isFormValid alone already gates it there.
                .disabled(!viewModel.isFormValid || (viewModel.editingItem != nil && !viewModel.hasChanges) || isSavingRule)
            }
            if viewModel.editingItem != nil {
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        requestDeleteTransaction()
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    // A non-recurring transaction used to be removed immediately from the
                    // toolbar, beside Save. Keep deletion one deliberate step away from the
                    // primary edit action; recurring transactions present their scope chooser
                    // instead.
                    .confirmationDialog(
                        "Delete this transaction?",
                        isPresented: $showingDeleteConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button("Delete", role: .destructive) {
                            deleteTransaction()
                        }
                        Button("Cancel", role: .cancel) { }
                    } message: {
                        Text("This action cannot be undone.")
                    }
                    .confirmationDialog(
                        "This is part of a recurring series",
                        isPresented: Binding(
                            get: { pendingRecurrenceAction != nil },
                            set: { if !$0 { pendingRecurrenceAction = nil } }
                        ),
                        titleVisibility: .visible
                    ) {
                        Button("This transaction", role: .destructive) { applyPendingAction(scope: .thisOnly) }
                        Button("This and future", role: .destructive) { applyPendingAction(scope: .thisAndFuture) }
                        Button("Cancel", role: .cancel) { pendingRecurrenceAction = nil }
                    }
                }
            }
        }
        .onAppear {
            viewModel.setTransactionViewModel()
            updateScanTipEligibility()
            if let scan = pendingInitialScan {
                pendingInitialScan = nil
                Task {
                    let learnedMerchants = (try? await viewModel.repo.fetchMerchantCategoryMappings()) ?? [:]
                    await viewModel.applyReceiptScan(scan, learnedMerchants: learnedMerchants)
                }
            }
        }
        .onChange(of: viewModel.transactionType) { _, _ in updateScanTipEligibility() }
        // Full-screen, not a sheet: a viewfinder is edge-to-edge like the system Camera app, and a
        // sheet's rounded corners and grabber would fight that.
        .fullScreenCover(isPresented: $showingDocumentScanner) {
            ReceiptCameraView { result in
                PerformanceAuditRecorder.event("Receipt.dismiss.request", metadata: ReceiptImageAudit.context)
                showingDocumentScanner = false
                switch result {
                case .success(let images):
                    guard !images.isEmpty else { return } // user cancelled — leave the form alone
                    processReceiptImages(images)
                case .failure:
                    // Not `error.localizedDescription`: a capture failure is a raw
                    // AVFoundationErrorDomain code (e.g. -11800, "Unable to capture media" — the
                    // simulator has no camera at all) that means nothing to a user reading it.
                    receiptScanErrorMessage = String(localized: "Couldn't read this receipt — try better light, or enter it manually")
                }
            }
        }
        .photosPicker(isPresented: $showingPhotoPicker, selection: $photoPickerItem, matching: .images)
        .onChange(of: photoPickerItem) { _, item in
            guard let item else { return }
            Task {
                defer { photoPickerItem = nil }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    receiptScanErrorMessage = String(localized: "Couldn't read this receipt — try better light, or enter it manually")
                    return
                }
                processReceiptImages([image])
            }
        }
        .overlay {
            if isProcessingReceiptScan {
                ProgressView("Reading receipt…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .alert(
            "Couldn't read this receipt",
            isPresented: Binding(
                get: { receiptScanErrorMessage != nil },
                set: { if !$0 { receiptScanErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(receiptScanErrorMessage ?? "")
        }
        // An alert, not a confirmation dialog: on iOS 26 a dialog anchored to a button drops
        // its Cancel action.
        .alert(
            "Record past dates too?",
            isPresented: Binding(
                get: { pastDatesToConfirm != nil },
                set: { if !$0 { pastDatesToConfirm = nil } }
            ),
            presenting: pastDatesToConfirm
        ) { _ in
            Button("Yes, record them") { saveRule(recordPastDates: true) }
            Button("No, skip them") { saveRule(recordPastDates: false) }
            // The catch-up pass that ran before the question may have changed data.
            Button("Cancel", role: .cancel) { dataChanged.bump() }
        } message: { dates in
            Text(EditAddTransactionViewModel.pastDatesMessage(dates))
        }
        .alert("Couldn't save", isPresented: $viewModel.showingErrorAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage)
        }
    }

    /// Mirrors the scan button's own visibility guard so `ScanReceiptTip` never targets a control
    /// that isn't on screen (opening the sheet in edit mode, or switching to Transfer).
    private func updateScanTipEligibility() {
        ScanReceiptTip.isEligible = viewModel.editingItem == nil && viewModel.editingRule == nil && viewModel.transactionType != .transfer
    }

    /// This sheet's own in-form "Scan receipt" toolbar button. The shell-level shortcut next to
    /// "+ Add" has its own separate flow (ReceiptScanShortcut) — it never calls this, since it
    /// runs capture before this sheet even opens.
    private func openReceiptSourceDialog() {
        // Amount auto-focuses on sheet open, and CurrencyAmountField only syncs its visible
        // text from `amount` while unfocused — so if the keyboard is still up when a scan
        // lands, the amount updates internally but never renders. Drop focus now.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        ScanReceiptTip().invalidate(reason: .actionPerformed)
        showingReceiptSourceDialog = true
    }

    /// Checks camera access before presenting `VNDocumentCameraViewController` rather than after:
    /// a denied permission doesn't stop that controller from being presented, it just fails to show
    /// a live feed and surfaces as an opaque `AVFoundationErrorDomain -11852` alert once capture is
    /// attempted — not something a user could act on.
    private func requestCameraAccessThenScan() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showingDocumentScanner = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        showingDocumentScanner = true
                    } else {
                        showingCameraPermissionAlert = true
                    }
                }
            }
        case .denied, .restricted:
            showingCameraPermissionAlert = true
        @unknown default:
            showingCameraPermissionAlert = true
        }
    }

    /// Runs Vision recognition + parsing off the main actor, then applies the result on it — the
    /// form's own values are never touched while `isProcessingReceiptScan` is true.
    private func processReceiptImages(_ images: [UIImage]) {
        isProcessingReceiptScan = true
        Task {
            defer { isProcessingReceiptScan = false }
            do {
                ReceiptScanDebug.beginScan("form")
                for image in images {
                    ReceiptScanDebug.log(step: "input", ReceiptScanDebug.describe(image))
                }
                let document = try await ReceiptTextRecognizer.recognize(in: images)
                ReceiptScanDebug.log(
                    step: "ocr",
                    "\(document.lines.count) lines, confidence \(document.meanConfidence), "
                    + "rows \(document.rows.count)"
                )
                guard !document.lines.isEmpty else {
                    receiptScanErrorMessage = String(localized: "Couldn't read this receipt — try better light, or enter it manually")
                    return
                }
                let scan = ReceiptParser.parse(document)
                ReceiptScanDebug.log(
                    step: "parsed",
                    "total=\(String(describing: scan.total)) "
                    + "candidates=\(scan.totalCandidates) "
                    + "merchant=\(scan.merchant ?? "nil") "
                    + "date=\(String(describing: scan.date)) clamped=\(scan.dateWasClamped)"
                )
                let learnedMerchants = (try? await viewModel.repo.fetchMerchantCategoryMappings()) ?? [:]
                await viewModel.applyReceiptScan(scan, learnedMerchants: learnedMerchants)
            } catch {
                // Same reasoning as the capture-failure case above: a raw Vision/AVFoundation
                // error isn't something a user reading an alert can act on.
                receiptScanErrorMessage = String(localized: "Couldn't read this receipt — try better light, or enter it manually")
            }
        }
    }

    private func saveTransaction() {
        if viewModel.editingRule != nil {
            saveRule()
            return
        }
        guard let existing = viewModel.editingItem else {
            Task {
                do {
                    if viewModel.isRecurring {
                        try await viewModel.saveRecurringTransaction()
                    } else {
                        // Guard nil (don't `else if`): a nil input must not fall through
                        // to the success path and show a false "saved". isFormValid gates
                        // the button, so this is defensive but explicit.
                        guard let input = viewModel.buildInput() else { return }
                        try await viewModel.repo.add(input)
                    }
                    dataChanged.bump()
                    // Must run before resetForm() clears receiptMerchant, and regardless of
                    // whether the user accepted the guessed category or corrected it — the
                    // correction is exactly what the learned tier needs.
                    await viewModel.recordReceiptLearningIfNeeded()
                    if viewModel.addAnother {
                        savedMessage = viewModel.savedMessage
                        viewModel.resetForm()
                        savedCount += 1     // fires .sensoryFeedback(.success)
                        refocusToken += 1   // clears + re-focuses Amount (Task 2)
                        flashSavedToast()
                    } else {
                        dismiss()
                    }
                } catch {
                    // Keep the filled form; surface the existing error alert. No toast/haptic.
                    viewModel.errorMessage = error.localizedDescription
                    viewModel.showingErrorAlert = true
                }
            }
            return
        }
        guard let input = viewModel.buildInput() else { return }
        if existing.recurrenceRuleId != nil {
            pendingRecurrenceAction = .save(input)
        } else {
            Task {
                try? await viewModel.repo.update(id: existing.id, with: input)
                dataChanged.bump()
                dismiss()
            }
        }
    }

    /// Rule-edit save. With no answer yet, it first asks about unrecorded past dates (#471).
    private func saveRule(recordPastDates: Bool? = nil) {
        guard !isSavingRule else { return }
        isSavingRule = true
        Task {
            do {
                if recordPastDates == nil {
                    let dates = try await viewModel.unrecordedPastDates(materializationService: materializationService)
                    if !dates.isEmpty {
                        pastDatesToConfirm = dates
                        isSavingRule = false
                        return
                    }
                }
                try await viewModel.saveRuleEdits(materializationService: materializationService, recordPastDates: recordPastDates ?? false)
                dataChanged.bump()
                dismiss()
            } catch {
                viewModel.errorMessage = error.localizedDescription
                viewModel.showingErrorAlert = true
                isSavingRule = false
            }
        }
    }

    private func deleteTransaction() {
        guard let existing = viewModel.editingItem else { return }
        if existing.recurrenceRuleId != nil {
            pendingRecurrenceAction = .delete
        } else {
            Task {
                try? await viewModel.repo.delete(id: existing.id)
                dataChanged.bump()
                dismiss()
            }
        }
    }

    private func requestDeleteTransaction() {
        guard let existing = viewModel.editingItem else { return }
        if existing.recurrenceRuleId != nil {
            deleteTransaction()
        } else {
            showingDeleteConfirmation = true
        }
    }

    private func applyPendingAction(scope: RecurrenceEditScope) {
        guard let action = pendingRecurrenceAction,
              let existing = viewModel.editingItem,
              let ruleId = existing.recurrenceRuleId else {
            pendingRecurrenceAction = nil
            return
        }
        pendingRecurrenceAction = nil
        Task {
            switch (action, scope) {
            case (.save(let input), .thisOnly):
                try? await viewModel.repo.update(id: existing.id, with: input)

            case (.save(let input), .thisAndFuture):
                try? await viewModel.saveThisAndFuture(input, ruleId: ruleId, materializationService: materializationService)

            case (.delete, .thisOnly):
                try? await viewModel.repo.delete(id: existing.id)

            case (.delete, .thisAndFuture):
                let dayBefore = Calendar.current.date(byAdding: .day, value: -1, to: existing.timestamp) ?? existing.timestamp
                try? await viewModel.repo.closeRecurrenceRule(id: ruleId, endDate: dayBefore)
                try? await viewModel.repo.deleteOccurrences(recurrenceRuleId: ruleId, from: existing.timestamp)
            }
            dataChanged.bump()
            dismiss()
        }
    }

    private func flashSavedToast() {
        toastTask?.cancel()
        showSavedToast = true
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { showSavedToast = false }
        }
    }
}
