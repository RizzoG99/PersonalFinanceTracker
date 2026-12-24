//
//  EditAddTransactionViewModel.swift
//  PersonalFinanceTraker
//
//  Created by Gabriele Rizzo on 14/10/25.
//

import Foundation
import SwiftData

@Observable @MainActor
final class EditAddTransactionViewModel {
    var transactionName: String = ""
    var amount: Double = 0.0
    var transactionType: TransactionType = .expense
    var currencyCode: String = "EUR"
    var date: Date = Date.now
    var selectedCategory: CategorySnapshot?
    var availableCategories: [CategorySnapshot] = []
    var availableGoals: [GoalSnapshot] = []
    /// Transaction count per category, used to surface the most-used categories first in the compact
    /// picker. Empty until setTransactionViewModel() tallies it. [[category-usage-ordering]]
    var categoryUsage: [PersistentIdentifier: Int] = [:]
    var selectedGoal: GoalSnapshot?
    var availableTravels: [TravelSnapshot] = []
    var selectedTravelId: UUID?

    /// Creates a travel from inside the form and selects it, so the user lands back on the
    /// form with the new travel already chosen rather than having to pick it again.
    func createAndSelectTravel(name: String, symbolName: String) async {
        guard let id = try? await repo.addTravel(name: name, symbolName: symbolName) else { return }
        availableTravels = (try? await repo.fetchTravels()) ?? availableTravels
        selectedTravelId = id
    }
    var showingDatePicker: Bool = false
    var showingCategoryPicker: Bool = false
    var showingErrorAlert: Bool = false
    var errorMessage: String = ""
    var isRecurring: Bool = false
    var recurrenceFrequency: RecurrenceFrequency = .monthly
    var recurrenceInterval: Int = 1
    /// Rule-edit mode's "record it for me" switch (#471); starts at the rule's own value.
    var autoRecord: Bool = true
    /// When on, saving reopens a blank form in place instead of dismissing, so the
    /// user can log several in a row. Session-only, Add-mode only. Deliberately NOT
    /// touched by resetForm() — it must survive across the sequential saves.
    var addAnother: Bool = false

    // MARK: - Receipt scan

    /// What the last scan filled/couldn't read, shown as a one-line status under the form.
    /// nil when nothing has been scanned yet.
    var receiptStatusMessage: String?
    /// Populated only when the parser found several disagreeing total candidates — the form shows
    /// these as chips instead of guessing. Cleared once one is picked.
    var receiptTotalCandidates: [Decimal] = []
    /// The merchant string from the most recent scan, kept as the learning key even if the user
    /// later edits the Name field — a correction should still teach next time's category guess.
    private(set) var receiptMerchant: String?

    // A scanned field is "still showing what the scan set" — tracked by value equality against
    // what was written, not by intercepting edits. This means a rescan can safely overwrite its own
    // prior guess (the field still equals it) while never touching a value the user changed away
    // from it (equality breaks the moment they edit it). See applyReceiptScan().
    private var scanAppliedAmount: Double?
    private var scanAppliedDate: Date?
    private var scanAppliedCategoryId: PersistentIdentifier?
    private var scanAppliedName: String?

    var isAmountFromScan: Bool { scanAppliedAmount != nil && scanAppliedAmount == amount }
    var isDateFromScan: Bool { scanAppliedDate != nil && scanAppliedDate == date }
    var isCategoryFromScan: Bool { scanAppliedCategoryId != nil && scanAppliedCategoryId == selectedCategory?.persistentId }
    var isNameFromScan: Bool { scanAppliedName != nil && scanAppliedName == transactionName }
    /// True while any field still shows what the last scan wrote — drives the one-time "review
    /// before saving" banner instead of repeating that caption under every affected field.
    var hasScannedFields: Bool { isAmountFromScan || isDateFromScan || isCategoryFromScan || isNameFromScan }

    let editingItem: TransactionSnapshot?
    /// Set when this sheet is editing a *rule* (RecurringView's row tap, #152) rather than a
    /// transaction. Mutually exclusive with `editingItem` — a rule with no materialized occurrence
    /// has no transaction to edit instead.
    let editingRule: RecurrenceRuleSnapshot?
    let repo: any ITransactionRepository
    private let draft: TransactionDraft?
    /// True when the shell-level "Scan receipt" shortcut already has a result waiting to be
    /// applied — same reasoning as `draft` in `shouldAutoFocusAmount`: the keyboard grabbing
    /// Amount here would win the race against the scan's own fill and hide it (CurrencyAmountField
    /// only refreshes its visible text while unfocused).
    private let hasPendingReceiptScan: Bool

    /// The user-editable fields, snapshotted once loading finishes — lets `hasChanges` tell "the
    /// user actually touched something" apart from "the async category/goal load just hasn't
    /// finished yet". Edit mode only; stays nil in Add mode, where `hasChanges` isn't consulted.
    private struct FormSnapshot: Equatable {
        var name: String
        var amount: Double
        var type: TransactionType
        var date: Date
        var category: CategorySnapshot?
        var goal: GoalSnapshot?
        var travelId: UUID?
    }
    private var originalFormSnapshot: FormSnapshot?
    private var currentFormSnapshot: FormSnapshot {
        FormSnapshot(name: transactionName, amount: amount, type: transactionType, date: date, category: selectedCategory, goal: selectedGoal, travelId: selectedTravelId)
    }

    /// Edit mode's nav-bar save button stays disabled until this is true — editing an existing
    /// transaction without changing anything has nothing to save. Always false in Add mode
    /// (`originalFormSnapshot` is never set there); callers should gate on `editingItem != nil`
    /// rather than relying on that, since it's an implementation detail of when the snapshot
    /// gets captured.
    var hasChanges: Bool {
        guard let originalFormSnapshot else { return false }
        return currentFormSnapshot != originalFormSnapshot
    }

    init(
        editingItem: TransactionSnapshot? = nil,
        editingRule: RecurrenceRuleSnapshot? = nil,
        draft: TransactionDraft? = nil,
        repo: any ITransactionRepository,
        hasPendingReceiptScan: Bool = false
    ) {
        self.editingItem = editingItem
        self.editingRule = editingRule
        self.draft = draft
        self.repo = repo
        self.hasPendingReceiptScan = hasPendingReceiptScan
        if let item = editingItem {
            populateForm(from: item)
        } else if let editingRule {
            populateForm(from: editingRule)
        } else if let draft {
            populateForm(from: draft)
        }
        #if DEBUG
        // `-seedReceiptTotalCandidates` (#215): the "Which total is right?" chips without a scan.
        if editingItem == nil, ProcessInfo.processInfo.arguments.contains("-seedReceiptTotalCandidates") {
            receiptTotalCandidates = [12.5, 15]
        }
        #endif
    }

    /// The open-time load, kept so work that *needs* it can wait rather than race it. Category
    /// inference on a scan is the case that made this necessary: it ran from its own `Task` started
    /// in the same `onAppear`, and since this one fetches three times (categories, goals, and every
    /// transaction for the usage tally) while the scan path fetches once, the scan reliably won and
    /// inferred against an empty category list. Amount, date and merchant filled normally, so the
    /// symptom was a scan that got everything *except* the category (device report, 2026-08-29).
    @ObservationIgnored
    private var loadTask: Task<Void, Never>?

    /// Waits for the open-time load. Tests use it instead of a fixed sleep, which raced the
    /// load on slower CI machines (Xcode Cloud, 2026-10-09).
    func waitUntilLoaded() async { await loadTask?.value }

    func setTransactionViewModel() {
        loadTask = Task {
            availableCategories = (try? await repo.fetchCategories()) ?? []
            availableGoals = (try? await repo.fetchGoals()) ?? []
            availableTravels = (try? await repo.fetchTravels()) ?? []

            // Tally category usage so the compact picker can show the most-used first. One fetch on
            // open; fine for a personal dataset. ponytail: if this ever gets slow on huge histories,
            // move the count into the repository as a grouped query.
            let txns = (try? await repo.fetchAll()) ?? []
            var usage: [PersistentIdentifier: Int] = [:]
            for tx in txns { if let id = tx.categoryId { usage[id, default: 0] += 1 } }
            categoryUsage = usage

            // Set selectedCategory from editingItem.categoryId if editing
            if let catId = editingItem?.categoryId {
                selectedCategory = availableCategories.first { $0.persistentId == catId }
            } else if let editingRule {
                // categoryId first (same persistentId match as a transaction); a rule imported
                // before its category resolved, or restored from a backup, falls back to matching
                // by name + type — without this fallback buildInput() returns nil and the rule can
                // never be saved (#152).
                selectedCategory = editingRule.categoryId.flatMap { catId in
                    availableCategories.first { $0.persistentId == catId }
                } ?? availableCategories.first {
                    $0.name == editingRule.category && $0.transactionType == transactionType
                }
            } else if let draft {
                selectedCategory = availableCategories.first {
                    $0.name == draft.categoryName && $0.transactionType == draft.transactionType
                }
            }

            // Pre-select goal when editing a transfer or a goal-linked rule, or paying one (#206)
            if let goalId = editingItem?.goalId ?? editingRule?.goalId ?? draft?.goalId {
                selectedGoal = availableGoals.first { $0.id == goalId }
            }

            // Pre-select the travel when editing an already-tagged transaction.
            if let editingItem, let travelId = editingItem.travelId,
               availableTravels.contains(where: { $0.id == travelId }) {
                selectedTravelId = travelId
            }

            if editingItem == nil && editingRule == nil {
                currencyCode = UserDefaults.standard.string(forKey: "app_base_currency") ?? "EUR"
            } else if editingItem != nil {
                // Everything above (category/goal resolution included) has landed — this is the
                // form as loaded, before the user has touched anything. Rule mode skips this: its
                // Save button is gated on isFormValid alone (editingItem == nil), so hasChanges is
                // never consulted there — see the toolbar's .disabled(...) in EditAddTransactionView.
                originalFormSnapshot = currentFormSnapshot
            }
        }
    }

    /// Transaction types offered in the picker. Transfer needs a goal to move money into, so it is
    /// hidden when there are no goals — unless the form is already on Transfer (editing an existing
    /// transfer, or goals still loading), so we never hide the currently-selected type.
    var availableTypes: [TransactionType] {
        if availableGoals.isEmpty && transactionType != .transfer {
            return TransactionType.allCases.filter { $0 != .transfer }
        }
        return TransactionType.allCases
    }

    /// Name is optional: a blank name renders the localized category as the title in the list
    /// (TransactionItemView), so validity is amount + a non-future date + a category (or a goal for
    /// transfers). A new recurring transaction may also start later (#472). The date check is
    /// skipped in rule mode — a rule's `startDate` can be in the future, and it's shown read-only
    /// there anyway (see TransactionFormView), never something the user just typed.
    var isFormValid: Bool {
        amount > 0 &&
        (editingRule != nil || date <= Date.now || isScheduled) &&
        (transactionType == .transfer ? selectedGoal != nil : selectedCategory != nil)
    }

    private var isAddMode: Bool { editingItem == nil && editingRule == nil }

    /// A new recurring transaction whose first occurrence is still ahead (#472): saving creates
    /// only the rule, and the materialization pass records that occurrence when it's due.
    var isScheduled: Bool {
        isAddMode && isRecurring && date > .now && date <= latestDate
    }

    /// A year ahead, as far as `nextOccurrence` looks, so Recurring can always show the first date.
    /// No limit when editing: the picker must not move a date that is already saved.
    var latestDate: Date {
        guard isAddMode else { return .distantFuture }
        return Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .distantFuture
    }

    /// Shown under the date when it's in the future: when it will be recorded, or why Save is off.
    var dateNote: String? {
        guard editingRule == nil, date > .now else { return nil }
        if isScheduled {
            return String(localized: "It will be recorded on \(Self.mediumDateFormatter.string(from: date)).")
        }
        guard isAddMode else { return String(localized: "Choose today or an earlier date.") }
        // Repeat on but not schedulable: past `latestDate`, which only a scan or a draft can set.
        return isRecurring
            ? String(localized: "Choose a date within the next year.")
            : String(localized: "Choose today or an earlier date, or turn on Repeat.")
    }

    /// The "Keep adding" toast. Read it before `resetForm()`.
    var savedMessage: String {
        isScheduled
            ? String(localized: "Scheduled for \(Self.mediumDateFormatter.string(from: date))")
            : String(localized: "Transaction saved")
    }

    /// Widget reviews arrive with a complete draft, and the scan shortcut arrives with a receipt
    /// already parsed — both cases keep the keyboard closed so the user inspects the populated
    /// transaction before deciding to save it, rather than the keyboard grabbing Amount and racing
    /// (and winning against) the fill that's about to land.
    var shouldAutoFocusAmount: Bool {
        editingItem == nil && editingRule == nil && draft == nil && !hasPendingReceiptScan
    }

    private static let mediumDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    var formattedDate: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return Self.mediumDateFormatter.string(from: date)
    }

    /// Categories for the current type, most-used first (alphabetical tiebreak) so the common picks
    /// sit at the front of the compact horizontal picker.
    var filteredCategories: [CategorySnapshot] {
        availableCategories
            .filter { $0.transactionType == transactionType }
            .sorted { lhs, rhs in
                let l = categoryUsage[lhs.persistentId] ?? 0
                let r = categoryUsage[rhs.persistentId] ?? 0
                if l != r { return l > r }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    func selectCreatedCategory(_ category: CategorySnapshot) {
        availableCategories.removeAll { $0.id == category.id }
        availableCategories.append(category)
        selectedCategory = category
    }

    /// Fills the form from a receipt scan. Only overwrites a field that's still at its default
    /// *or* still equal to what an earlier scan set — see the `scanApplied*`/`is*FromScan`
    /// properties above for why that single equality check covers both "untouched" and "rescan
    /// replaces its own prior guess" without ever touching a hand-typed value.
    func applyReceiptScan(_ scan: ReceiptScan, learnedMerchants: [String: UUID]) async {
        var filled: [String] = []
        var notes: [String] = []
        receiptTotalCandidates = []

        let amountEditable = amount == 0 || isAmountFromScan
        ReceiptScanDebug.log(
            step: "apply",
            "form amount before=\(amount) editable=\(amountEditable) "
            + "scanAppliedAmount=\(String(describing: scanAppliedAmount)) "
            + "incoming total=\(String(describing: scan.total)) candidates=\(scan.totalCandidates)"
        )
        if amountEditable {
            if let total = scan.total {
                amount = Double(truncating: total as NSDecimalNumber)
                scanAppliedAmount = amount
                filled.append(String(localized: "amount"))
            } else if !scan.totalCandidates.isEmpty {
                receiptTotalCandidates = scan.totalCandidates
            } else {
                notes.append(String(localized: "Couldn't read the amount"))
            }
        }

        let dateEditable = Calendar.current.isDateInToday(date) || isDateFromScan
        if dateEditable, !scan.dateWasClamped, let scannedDate = scan.date {
            date = scannedDate
            scanAppliedDate = scannedDate
            filled.append(String(localized: "date"))
        }
        if scan.dateWasClamped {
            notes.append(String(localized: "Couldn't read the date, using today"))
        }

        // Refund receipts flip the type to Income, but only while no category is picked yet —
        // TransactionFormView clears category/goal on type change, so flipping under an existing
        // pick would silently wipe it.
        if scan.isRefund, selectedCategory == nil, transactionType != .transfer {
            transactionType = .income
        }

        if let merchant = scan.merchant { receiptMerchant = merchant }

        // Categories are loaded asynchronously when the form opens; without this the inference
        // below can run against an empty pool and silently produce no category at all.
        await loadTask?.value

        let categoryEditable = selectedCategory == nil || isCategoryFromScan
        if categoryEditable, transactionType != .transfer {
            let inferred = await ReceiptCategoryInferrer.infer(
                merchant: scan.merchant,
                merchantAddress: scan.merchantAddress,
                transactionType: transactionType,
                categories: availableCategories,
                learnedMerchants: learnedMerchants,
                usage: categoryUsage
            )
            if let inferred {
                selectedCategory = inferred.category
                scanAppliedCategoryId = inferred.category.persistentId
                if inferred.isGuess {
                    // Deliberately *not* added to `filled`. Claiming to have filled the category
                    // from a receipt that said nothing about it is what made a wrong guess read as
                    // a confident answer, and the user had no cue to check it.
                    notes.append(String(localized: "Guessed the category — check it"))
                } else {
                    filled.append(String(localized: "category"))
                }
            }
        }

        let nameEditable = transactionName.isEmpty || isNameFromScan
        if nameEditable, let merchant = scan.merchant {
            transactionName = merchant
            scanAppliedName = merchant
            filled.append(String(localized: "merchant"))
        }

        ReceiptScanDebug.log(
            step: "done",
            "amount=\(amount) category=\(selectedCategory?.name ?? "nil") "
            + "name=\(transactionName) candidatesShown=\(receiptTotalCandidates)"
        )

        if filled.isEmpty && notes.isEmpty && receiptTotalCandidates.isEmpty {
            receiptStatusMessage = String(localized: "Couldn't read this receipt — try better light, or enter it manually")
        } else {
            var parts: [String] = []
            if !filled.isEmpty {
                parts.append(String(localized: "Filled \(filled.joined(separator: ", "))"))
            }
            parts.append(contentsOf: notes)
            receiptStatusMessage = parts.joined(separator: ". ")
        }
    }

    /// Called when the user taps a candidate chip to resolve an ambiguous total.
    func selectReceiptTotalCandidate(_ candidate: Decimal) {
        amount = Double(truncating: candidate as NSDecimalNumber)
        scanAppliedAmount = amount
        receiptTotalCandidates = []
    }

    /// Whenever a scan happened on this transaction, teach the merchant → category pairing from
    /// whatever category ends up selected at save time — including a user's correction, which is
    /// exactly the signal the learned tier needs. Never fires for a typed-only transaction (no
    /// `receiptMerchant`), since a hand-typed name is too inconsistent to learn from.
    func recordReceiptLearningIfNeeded() async {
        guard let receiptMerchant, let categoryId = selectedCategory?.id else { return }
        try? await repo.saveMerchantCategoryMapping(
            merchant: ReceiptCategoryInferrer.normalize(receiptMerchant),
            categoryId: categoryId
        )
    }

    func buildInput() -> TransactionInput? {
        guard amount > 0 else { return nil }
        if transactionType == .transfer {
            guard selectedGoal != nil else { return nil }
        } else {
            guard selectedCategory != nil else { return nil }
        }
        // expenses and transfers stored negative, income positive
        let finalAmount = transactionType == .income ? Decimal(amount) : -Decimal(amount)
        // transfers have no category; label them by their goal
        let categoryLabel = transactionType == .transfer
            ? selectedGoal.map { "→ \($0.name)" } ?? ""
            : selectedCategory?.name ?? ""
        return TransactionInput(
            timestamp: date,
            amount: finalAmount,
            note: transactionName,
            category: categoryLabel,
            currencyCode: currencyCode,
            goalId: selectedGoal?.id,
            travelId: selectedTravelId,
            categoryPersistentId: selectedCategory?.persistentId
        )
    }

    /// nil when not recurring or editing an existing transaction. Transfers keep `goalId` (#209).
    func buildRecurrenceRuleInput() -> RecurrenceRuleInput? {
        guard isRecurring, editingItem == nil,
              let input = buildInput() else { return nil }
        return RecurrenceRuleInput(
            frequency: recurrenceFrequency,
            interval: recurrenceInterval,
            startDate: input.timestamp,
            amount: input.amount,
            note: input.note,
            category: input.category,
            currencyCode: input.currencyCode,
            goalId: input.goalId,
            categoryPersistentId: input.categoryPersistentId
        )
    }

    /// Used for "this and future" edits: keeps the rule's cadence (frequency/interval/startDate)
    /// untouched — v1's edit form never shows those fields, and changing startDate would shift
    /// every future occurrence date — and applies only the template fields visible in the form.
    /// - Parameter autoRecord: nil keeps the rule's own value, so an edit never turns a
    ///   planned-only rule into an automatic one (#471).
    func buildRecurrenceRuleInput(preserving rule: RecurrenceRuleSnapshot, autoRecord: Bool? = nil) -> RecurrenceRuleInput? {
        guard let input = buildInput() else { return nil }
        return RecurrenceRuleInput(
            id: rule.id,
            frequency: rule.frequency,
            interval: rule.interval,
            startDate: rule.startDate,
            autoRecord: autoRecord ?? rule.autoRecord,
            amount: input.amount,
            note: input.note,
            category: input.category,
            currencyCode: input.currencyCode,
            goalId: input.goalId,
            categoryPersistentId: input.categoryPersistentId
        )
    }

    /// Creates the rule and immediately materializes its first occurrence, so the new
    /// transaction is visible right away instead of waiting for the next launch/foreground pass.
    /// A future start (#472) creates only the rule: recording it now would count money that
    /// hasn't moved yet.
    func saveRecurringTransaction() async throws {
        guard let ruleInput = buildRecurrenceRuleInput() else { return }
        try await repo.addRecurrenceRule(ruleInput)
        guard ruleInput.startDate <= .now else { return }
        let firstOccurrence = TransactionInput(
            timestamp: ruleInput.startDate,
            amount: ruleInput.amount,
            note: ruleInput.note,
            category: ruleInput.category,
            currencyCode: ruleInput.currencyCode,
            goalId: ruleInput.goalId,
            categoryPersistentId: ruleInput.categoryPersistentId,
            recurrenceRuleId: ruleInput.id
        )
        try await repo.materializeOccurrences(ruleId: ruleInput.id, inputs: [firstOccurrence], newCursor: ruleInput.startDate)
    }

    /// Rule-edit mode's switch is only for a live rule that takes money out (expense or
    /// transfer): income has no missed-payment handling, and a stopped rule records nothing.
    var showsAutoRecordSwitch: Bool {
        guard let editingRule else { return false }
        return editingRule.amount < 0 && editingRule.isActive(asOf: Calendar.current.startOfDay(for: .now))
    }

    /// The body of "record past dates too?": how many dates and which, so the user can see
    /// whether one was already paid by hand. A long list is cut short.
    static func pastDatesMessage(_ dates: [Date], locale: Locale = .current) -> String {
        let limit = 4
        // One per line: a formatted date can contain a comma of its own.
        let list = dates.prefix(limit)
            .map { $0.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)) }
            .joined(separator: "\n")
        if dates.count > limit {
            return String(localized: "\(dates.count) past dates are not recorded. The first ones:\n\(list)")
        }
        return String(localized: "\(dates.count) past dates are not recorded:\n\(list)")
    }

    /// The switch is turning a planned-only rule into an automatic one.
    private var turnsOnAutoRecord: Bool { editingRule?.autoRecord == false && autoRecord }

    /// Due dates before today that switching to automatic could still record (#471). Non-empty
    /// means: ask "record past dates too?" before saving. Empty when the switch isn't being turned
    /// on, and for a stopped rule, which records nothing. An occurrence due today isn't past.
    ///
    /// Runs the materialization pass first, while the rule is still planned-only, so payments
    /// already made move its cursor and are never recorded a second time.
    func unrecordedPastDates(
        materializationService: RecurrenceMaterializationService,
        today: Date = .now,
        calendar: Calendar = .current
    ) async throws -> [Date] {
        guard let editingRule, turnsOnAutoRecord else { return [] }
        _ = try await materializationService.materialize(using: repo, today: today, calendar: calendar)
        let startOfToday = calendar.startOfDay(for: today)
        guard let rule = try await repo.fetchRecurrenceRule(id: editingRule.id),
              rule.isActive(asOf: startOfToday) else { return [] }
        return RecurrenceOccurrenceCalculator.occurrenceDates(
            frequency: rule.frequency,
            interval: rule.interval,
            startDate: rule.startDate,
            ruleEndDate: rule.endDate,
            since: rule.lastMaterializedDate,
            through: startOfToday.addingTimeInterval(-1),
            calendar: calendar
        )
    }

    /// Rule-edit mode's save (#152): applies the template fields and the auto-record switch, via
    /// the same `preserving:` builder the "this and future" transaction-edit path already uses.
    /// Cadence and start date are never touched here — TransactionFormView shows them read-only in
    /// this mode. Only turning the switch on records anything right away (#471); otherwise the next
    /// materialize pass applies the new template to occurrences it hasn't generated yet.
    /// - Parameter recordPastDates: the answer to "record past dates too?". `false` skips them
    ///   and starts from the next one. Irrelevant when `unrecordedPastDates` is empty.
    func saveRuleEdits(
        materializationService: RecurrenceMaterializationService,
        recordPastDates: Bool = false,
        today: Date = .now,
        calendar: Calendar = .current
    ) async throws {
        guard let editingRule, buildInput() != nil else { return }
        let pastDates = try await unrecordedPastDates(materializationService: materializationService, today: today, calendar: calendar)
        // The pass may just have taken a variable bill's latest paid amount: don't write the
        // stale one back over it unless the user typed a new one.
        if turnsOnAutoRecord, amount == abs(Double(truncating: editingRule.amount as NSDecimalNumber)),
           let paid = try await repo.fetchRecurrenceRule(id: editingRule.id) {
            amount = abs(Double(truncating: paid.amount as NSDecimalNumber))
        }
        guard let ruleInput = buildRecurrenceRuleInput(preserving: editingRule, autoRecord: autoRecord) else { return }
        // Skip before switching: while the rule is still planned-only, no pass can record them.
        if !recordPastDates, let lastSkipped = pastDates.last {
            try await repo.advanceRecurrenceRule(id: editingRule.id, cursor: lastSkipped, amount: nil)
        }
        try await repo.updateRecurrenceRule(id: editingRule.id, with: ruleInput)
        if turnsOnAutoRecord {
            _ = try await materializationService.materialize(using: repo, today: today, calendar: calendar)
        }
    }

    /// "This and future" save of a recurring row: the rule takes the new template, and a live
    /// automatic rule then replaces the rows from this one on. A planned-only or stopped rule
    /// regenerates nothing, so deleting them would lose them (#471): only the edited row changes.
    func saveThisAndFuture(
        _ input: TransactionInput,
        ruleId: UUID,
        materializationService: RecurrenceMaterializationService
    ) async throws {
        guard let existing = editingItem,
              let rule = try await repo.fetchRecurrenceRule(id: ruleId),
              let ruleInput = buildRecurrenceRuleInput(preserving: rule) else { return }
        try await repo.updateRecurrenceRule(id: ruleId, with: ruleInput)
        guard rule.autoRecord, rule.isActive(asOf: Calendar.current.startOfDay(for: .now)) else {
            try await repo.update(id: existing.id, with: input)
            return
        }
        try await repo.deleteOccurrences(recurrenceRuleId: ruleId, from: existing.timestamp)
        // deleteOccurrences just removed the row being edited (its timestamp >= cutoff) along
        // with any later ones. Re-materialize immediately — dismissing the sheet is neither a
        // launch nor a foreground transition, so without this call the edited transaction would
        // stay missing from Activity until the user backgrounds/relaunches the app.
        _ = try await materializationService.materialize(using: repo)
    }

    func saveTransaction() {
        guard let input = buildInput() else { return }
        Task {
            if let existing = editingItem {
                try? await repo.update(id: existing.id, with: input)
            } else {
                try? await repo.add(input)
            }
        }
    }

    private func populateForm(from item: TransactionSnapshot) {
        date = item.timestamp
        amount = abs(Double(truncating: item.amount as NSDecimalNumber))
        transactionName = item.note
        currencyCode = item.currencyCode

        let type: TransactionType = item.goalId != nil ? .transfer
            : item.amount < 0 ? .expense : .income
        transactionType = type

        // selectedCategory set in setTransactionViewModel() after categories load
    }

    private func populateForm(from rule: RecurrenceRuleSnapshot) {
        date = rule.startDate
        amount = abs(Double(truncating: rule.amount as NSDecimalNumber))
        transactionName = rule.note
        currencyCode = rule.currencyCode
        transactionType = rule.goalId != nil ? .transfer : rule.amount < 0 ? .expense : .income
        isRecurring = true
        recurrenceFrequency = rule.frequency
        recurrenceInterval = rule.interval
        autoRecord = rule.autoRecord
        // selectedCategory set in setTransactionViewModel() after categories load
    }

    private func populateForm(from draft: TransactionDraft) {
        amount = draft.amount
        transactionName = draft.note
        transactionType = draft.transactionType
        currencyCode = draft.currencyCode
        date = draft.date
        // selectedCategory is resolved after the asynchronous category load.
    }

    func resetForm() {
        transactionName = ""
        amount = 0
        transactionType = .expense
        currencyCode = UserDefaults.standard.string(forKey: "app_base_currency") ?? "EUR"
        date = Date()
        selectedCategory = nil
        selectedGoal = nil
        isRecurring = false
        recurrenceFrequency = .monthly
        recurrenceInterval = 1
        receiptStatusMessage = nil
        receiptTotalCandidates = []
        receiptMerchant = nil
        scanAppliedAmount = nil
        scanAppliedDate = nil
        scanAppliedCategoryId = nil
        scanAppliedName = nil
        // selectedTravelId is deliberately NOT reset: "Keep adding" exists for logging
        // several expenses in one sitting, and on a trip they all belong to the same
        // travel. Re-picking it per expense is the chore the folder is meant to avoid.
    }

}
