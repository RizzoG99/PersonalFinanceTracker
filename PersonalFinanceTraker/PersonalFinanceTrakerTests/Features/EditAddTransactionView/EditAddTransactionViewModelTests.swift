import Testing
import Foundation
import SwiftData
@testable import PersonalFinanceTraker

@Suite(.serialized)
struct EditAddTransactionViewModelTests {

    private func expenseCat() -> CategorySnapshot {
        .test(name: "Food", systemImage: "fork.knife", type: .expense)
    }

    private func incomeCat() -> CategorySnapshot {
        .test(name: "Salary", systemImage: "dollarsign", type: .income)
    }

    @MainActor
    private func makeVM(editingItem: TransactionSnapshot? = nil) -> EditAddTransactionViewModel {
        EditAddTransactionViewModel(editingItem: editingItem, repo: MockTransactionRepository())
    }

    @Test @MainActor func widgetDraftKeepsTheInitialReviewFormUnfocused() {
        let draft = TransactionDraft(
            amount: 12.5,
            transactionType: .expense,
            categoryName: "Food",
            note: "Lunch"
        )

        let vm = EditAddTransactionViewModel(draft: draft, repo: MockTransactionRepository())

        #expect(vm.amount == 12.5)
        #expect(vm.transactionType == .expense)
        #expect(vm.shouldAutoFocusAmount == false)
    }

    // MARK: - Receipt scan

    /// Reproduces the category race: `setTransactionViewModel()` loads the categories in its own
    /// `Task`, and a scan applied straight afterwards — which is exactly what the Home/Activity
    /// shortcut does on `onAppear` — used to infer against an empty pool and fill everything except
    /// the category. Fails without the `await loadTask?.value` in `applyReceiptScan`.
    @Test @MainActor func scanAppliedRightAfterOpeningStillGetsACategory() async {
        let repo = MockTransactionRepository()
        repo.stubbedCategories = [expenseCat(), incomeCat()]
        let vm = EditAddTransactionViewModel(editingItem: nil, repo: repo)

        // No `await` between these two on purpose — the bug only appears when the scan does not
        // give the loader a chance to finish first.
        vm.setTransactionViewModel()
        var scan = ReceiptScan()
        scan.total = 5.00
        scan.merchant = "Cremeria"
        await vm.applyReceiptScan(scan, learnedMerchants: [:])

        #expect(vm.selectedCategory != nil, "a scan must always leave the required category filled")
    }

    /// #454: when the parser finds no trustworthy total the editor must leave the amount alone, so a
    /// value the user already typed survives the scan and nothing is guessed in its place.
    @Test @MainActor func scanWithoutATotalKeepsTheTypedAmount() async {
        let vm = makeVM()
        vm.amount = 33

        await vm.applyReceiptScan(ReceiptScan(), learnedMerchants: [:])

        #expect(vm.amount == 33)
        #expect(vm.receiptTotalCandidates.isEmpty)
    }

    // MARK: isFormValid

    // Name is optional: a blank/whitespace name is valid as long as amount + category are set
    // (the list falls back to the localized category name for display).
    @Test @MainActor func validWhenNameIsEmpty() async throws {
        let vm = makeVM()
        vm.transactionName = ""
        vm.amount = 50
        vm.selectedCategory = expenseCat()
        #expect(vm.isFormValid == true)
    }

    @Test @MainActor func validWhenNameIsWhitespaceOnly() async throws {
        let vm = makeVM()
        vm.transactionName = "   "
        vm.amount = 50
        vm.selectedCategory = expenseCat()
        #expect(vm.isFormValid == true)
    }

    @Test @MainActor func invalidWhenAmountIsZero() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 0
        vm.selectedCategory = expenseCat()
        #expect(vm.isFormValid == false)
    }

    @Test @MainActor func invalidWhenAmountIsNegative() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = -50
        vm.selectedCategory = expenseCat()
        #expect(vm.isFormValid == false)
    }

    @Test @MainActor func invalidWhenNoCategoryForExpense() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 50
        vm.transactionType = .expense
        vm.selectedCategory = nil
        #expect(vm.isFormValid == false)
    }

    @Test @MainActor func invalidWhenNoCategoryForIncome() async throws {
        let vm = makeVM()
        vm.transactionName = "Salary"
        vm.amount = 2000
        vm.transactionType = .income
        vm.selectedCategory = nil
        #expect(vm.isFormValid == false)
    }

    @Test @MainActor func invalidWhenNoGoalForTransfer() async throws {
        let vm = makeVM()
        vm.transactionName = "Transfer"
        vm.amount = 500
        vm.transactionType = .transfer
        vm.selectedGoal = nil
        #expect(vm.isFormValid == false)
    }

    @Test @MainActor func invalidWhenDateIsInFuture() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 50
        vm.transactionType = .expense
        vm.selectedCategory = expenseCat()
        vm.date = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        #expect(vm.isFormValid == false)
    }

    @Test @MainActor func validWithAllRequiredFieldsSetForExpense() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 50
        vm.transactionType = .expense
        vm.selectedCategory = expenseCat()
        vm.date = Date()
        #expect(vm.isFormValid == true)
    }

    @Test @MainActor func validWithAllRequiredFieldsSetForIncome() async throws {
        let vm = makeVM()
        vm.transactionName = "Salary"
        vm.amount = 2000
        vm.transactionType = .income
        vm.selectedCategory = incomeCat()
        vm.date = Date()
        #expect(vm.isFormValid == true)
    }

    @Test @MainActor func selectCreatedCategoryAddsAndSelectsIt() async throws {
        let vm = makeVM()
        let original = expenseCat()
        let created = CategorySnapshot.test(name: "Books", systemImage: "book.fill", type: .expense)
        vm.availableCategories = [original]

        vm.selectCreatedCategory(created)

        #expect(vm.availableCategories.contains(created))
        #expect(vm.selectedCategory == created)
    }

    @Test @MainActor func validWithAllRequiredFieldsSetForTransfer() async throws {
        let vm = makeVM()
        vm.transactionName = "Transfer"
        vm.amount = 500
        vm.transactionType = .transfer
        vm.selectedGoal = .test(name: "Savings", targetAmount: 10000)
        vm.date = Date()
        #expect(vm.isFormValid == true)
    }

    // MARK: availableTypes (Transfer hidden without goals)

    @Test @MainActor func availableTypesHidesTransferWhenNoGoals() async throws {
        let vm = makeVM()
        vm.availableGoals = []
        #expect(!vm.availableTypes.contains(.transfer))
        #expect(vm.availableTypes.contains(.income))
        #expect(vm.availableTypes.contains(.expense))
    }

    @Test @MainActor func availableTypesIncludesTransferWhenGoalsExist() async throws {
        let vm = makeVM()
        vm.availableGoals = [.test(name: "Savings", targetAmount: 1000)]
        #expect(vm.availableTypes.contains(.transfer))
    }

    @Test @MainActor func availableTypesKeepsTransferWhenAlreadySelected() async throws {
        let vm = makeVM()
        vm.availableGoals = []
        vm.transactionType = .transfer
        // Never hide the currently-selected type (e.g. editing an existing transfer).
        #expect(vm.availableTypes.contains(.transfer))
    }

    // MARK: formattedDate

    @Test @MainActor func formattedDateIsToday() async throws {
        let vm = makeVM()
        vm.date = Date()
        // Compared against the same localized lookup the view model uses, not a hardcoded
        // English literal, so this doesn't depend on the test device's language (see
        // git history for the locale investigation this replaced).
        #expect(vm.formattedDate == String(localized: "Today"))
    }

    @Test @MainActor func formattedDateIsYesterday() async throws {
        let vm = makeVM()
        vm.date = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        #expect(vm.formattedDate == String(localized: "Yesterday"))
    }

    @Test @MainActor func formattedDateIsNeitherTodayNorYesterdayForOlderDate() async throws {
        let vm = makeVM()
        vm.date = Calendar.current.date(byAdding: .day, value: -10, to: Date())!
        #expect(vm.formattedDate != "Today")
        #expect(vm.formattedDate != "Yesterday")
        #expect(!vm.formattedDate.isEmpty)
    }

    @Test @MainActor func formattedDateForVeryOldDate() async throws {
        let vm = makeVM()
        let components = DateComponents(year: 2020, month: 1, day: 15)
        vm.date = Calendar.current.date(from: components)!
        #expect(vm.formattedDate != "Today")
        #expect(vm.formattedDate != "Yesterday")
        #expect(vm.formattedDate.contains("2020") || vm.formattedDate.contains("Jan"))
    }

    // MARK: filteredCategories

    @Test @MainActor func filteredCategoriesMatchesExpenseType() async throws {
        let vm = makeVM()
        vm.availableCategories = [expenseCat(), incomeCat()]
        vm.transactionType = .expense
        #expect(vm.filteredCategories.count == 1)
        #expect(vm.filteredCategories.first?.name == "Food")
    }

    @Test @MainActor func filteredCategoriesMatchesIncomeType() async throws {
        let vm = makeVM()
        vm.availableCategories = [expenseCat(), incomeCat()]
        vm.transactionType = .income
        #expect(vm.filteredCategories.count == 1)
        #expect(vm.filteredCategories.first?.name == "Salary")
    }

    @Test @MainActor func filteredCategoriesIsEmptyWhenNoCategoriesMatch() async throws {
        let vm = makeVM()
        vm.availableCategories = [expenseCat()]
        vm.transactionType = .income
        #expect(vm.filteredCategories.isEmpty)
    }

    @Test @MainActor func filteredCategoriesReturnsMultipleMatching() async throws {
        let vm = makeVM()
        vm.availableCategories = [
            .test(name: "Food", systemImage: "fork.knife", type: .expense),
            .test(name: "Entertainment", systemImage: "film", type: .expense),
            incomeCat(),
        ]
        vm.transactionType = .expense
        #expect(vm.filteredCategories.count == 2)
    }

    // MARK: buildInput

    @Test @MainActor func buildInputCreatesNegativeAmountForExpense() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 25
        vm.transactionType = .expense
        vm.selectedCategory = expenseCat()
        let input = vm.buildInput()
        #expect(input?.amount == -25)
        #expect(input?.note == "Lunch")
    }

    @Test @MainActor func buildInputCreatesPositiveAmountForIncome() async throws {
        let vm = makeVM()
        vm.transactionName = "Salary"
        vm.amount = 2000
        vm.transactionType = .income
        vm.selectedCategory = incomeCat()
        let input = vm.buildInput()
        #expect(input?.amount == 2000)
    }

    @Test @MainActor func buildInputReturnsNilWithNoCategory() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 25
        vm.transactionType = .expense
        vm.selectedCategory = nil
        #expect(vm.buildInput() == nil)
    }

    @Test @MainActor func buildInputPreservesCategory() async throws {
        let vm = makeVM()
        vm.transactionName = "Lunch"
        vm.amount = 25
        vm.transactionType = .expense
        let cat = expenseCat()
        vm.selectedCategory = cat
        let input = vm.buildInput()
        #expect(input?.category == "Food")
        #expect(input?.categoryPersistentId == cat.persistentId)
    }

    @Test @MainActor func buildInputForTransferWithGoal() async throws {
        let vm = makeVM()
        vm.transactionName = "Transfer"
        vm.amount = 500
        vm.transactionType = .transfer
        let goal = GoalSnapshot.test(name: "Savings", targetAmount: 10000)
        vm.selectedGoal = goal
        let input = vm.buildInput()
        #expect(input?.amount == -500)
        #expect(input?.goalId == goal.id)
    }

    @Test @MainActor func buildInputForTransferReturnsNilWithoutGoal() async throws {
        let vm = makeVM()
        vm.transactionName = "Transfer"
        vm.amount = 500
        vm.transactionType = .transfer
        vm.selectedGoal = nil
        #expect(vm.buildInput() == nil)
    }

    // MARK: init(editingItem:)

    @Test @MainActor func initWithNegativeTransactionSetsExpense() async throws {
        let snap = TransactionSnapshot.test(amount: -75, note: "Dinner", category: "Food")
        let vm = makeVM(editingItem: snap)
        #expect(vm.transactionName == "Dinner")
        #expect(vm.amount == 75)
        #expect(vm.transactionType == .expense)
    }

    @Test @MainActor func initWithPositiveTransactionSetsIncome() async throws {
        let snap = TransactionSnapshot.test(amount: 3000, note: "Salary", category: "Income")
        let vm = makeVM(editingItem: snap)
        #expect(vm.transactionName == "Salary")
        #expect(vm.amount == 3000)
        #expect(vm.transactionType == .income)
    }

    @Test @MainActor func initWithGoalIdSetsTransfer() async throws {
        let snap = TransactionSnapshot.test(amount: -500, note: "Transfer", category: "Goal", goalId: UUID())
        let vm = makeVM(editingItem: snap)
        #expect(vm.transactionType == .transfer)
        #expect(vm.transactionName == "Transfer")
    }

    @Test @MainActor func initPreservesTimestamp() async throws {
        let date = Calendar.current.date(byAdding: .day, value: -5, to: Date())!
        let snap = TransactionSnapshot.test(timestamp: date, amount: -75, note: "Dinner", category: "Food")
        let vm = makeVM(editingItem: snap)
        #expect(vm.date == date)
    }

    @Test @MainActor func initPreservesCurrencyCode() async throws {
        let snap = TransactionSnapshot.test(amount: -75, note: "Dinner", category: "Food", currencyCode: "GBP")
        let vm = makeVM(editingItem: snap)
        #expect(vm.currencyCode == "GBP")
    }

    @Test @MainActor func initStoresEditingItem() async throws {
        let snap = TransactionSnapshot.test(amount: -75, note: "Dinner", category: "Food")
        let vm = makeVM(editingItem: snap)
        #expect(vm.editingItem?.id == snap.id)
    }

    // MARK: resetForm

    @Test @MainActor func resetFormClearsNameAndAmount() async throws {
        let vm = makeVM()
        vm.transactionName = "Test"
        vm.amount = 100
        vm.resetForm()
        #expect(vm.transactionName == "")
        #expect(vm.amount == 0)
    }

    @Test @MainActor func resetFormClearsCategory() async throws {
        let vm = makeVM()
        vm.selectedCategory = expenseCat()
        vm.resetForm()
        #expect(vm.selectedCategory == nil)
    }

    @Test @MainActor func resetFormClearsGoal() async throws {
        let vm = makeVM()
        vm.selectedGoal = .test(name: "Savings", targetAmount: 10000)
        vm.resetForm()
        #expect(vm.selectedGoal == nil)
    }

    @Test @MainActor func resetFormResetsTypeToExpense() async throws {
        let vm = makeVM()
        vm.transactionType = .income
        vm.resetForm()
        #expect(vm.transactionType == .expense)
    }

    @Test @MainActor func resetFormResetsDateToNow() async throws {
        let vm = makeVM()
        vm.date = Calendar.current.date(byAdding: .day, value: -10, to: Date())!
        let beforeReset = Date()
        vm.resetForm()
        let afterReset = Date()
        #expect(vm.date >= beforeReset && vm.date <= afterReset)
    }

    @Test @MainActor func addAnotherDefaultsToFalse() async throws {
        let vm = makeVM()
        #expect(vm.addAnother == false)
    }

    @Test @MainActor func resetFormPreservesAddAnother() async throws {
        let vm = makeVM()
        vm.addAnother = true
        vm.transactionName = "Coffee"
        vm.amount = 3
        vm.resetForm()
        #expect(vm.addAnother == true)      // control flag survives across saves
        #expect(vm.transactionName == "")   // form fields still cleared
        #expect(vm.amount == 0)
    }

    @Test @MainActor func isFormValidIsFalseAfterReset() async throws {
        let vm = makeVM()
        vm.transactionName = "Coffee"
        vm.amount = 3
        vm.selectedCategory = expenseCat()
        vm.resetForm()
        #expect(vm.isFormValid == false)    // blank form can't be re-saved
    }

    // MARK: default initialization

    @Test @MainActor func initDefaultCreatesNilEditingItem() async throws {
        let vm = makeVM()
        #expect(vm.editingItem == nil)
    }

    @Test @MainActor func initDefaultSetsExpenseType() async throws {
        let vm = makeVM()
        #expect(vm.transactionType == .expense)
    }

    @Test @MainActor func initDefaultSetsEmptyName() async throws {
        let vm = makeVM()
        #expect(vm.transactionName == "")
    }

    @Test @MainActor func initDefaultSetsZeroAmount() async throws {
        let vm = makeVM()
        #expect(vm.amount == 0)
    }

    @Test @MainActor func initDefaultSetsEUR() async throws {
        let vm = makeVM()
        #expect(vm.currencyCode == "EUR")
    }

    @Test @MainActor func initDefaultSetsEmptyCategories() async throws {
        let vm = makeVM()
        #expect(vm.availableCategories.isEmpty)
    }

    // MARK: - Recurrence (create-time)

    @Test @MainActor func buildRecurrenceRuleInputIsNilWhenNotRecurring() async throws {
        let vm = makeVM()
        vm.transactionName = "Rent"
        vm.amount = 1200
        vm.selectedCategory = expenseCat()
        vm.isRecurring = false
        #expect(vm.buildRecurrenceRuleInput() == nil)
    }

    /// #209: a recurring transfer used to be saved as a one-off; the rule must keep its goal.
    @Test @MainActor func buildRecurrenceRuleInputKeepsGoalForTransfers() async throws {
        let vm = makeVM()
        let goal = GoalSnapshot.test(name: "Vacation", targetAmount: 1000)
        vm.transactionName = ""
        vm.amount = 200
        vm.transactionType = .transfer
        vm.selectedGoal = goal
        vm.isRecurring = true
        let rule = try #require(vm.buildRecurrenceRuleInput())
        #expect(rule.goalId == goal.id)
        #expect(rule.amount == -200)
        #expect(rule.category == "→ Vacation")
    }

    @Test @MainActor func editingGoalRuleOpensAsTransferWithItsGoal() async throws {
        let goal = GoalSnapshot.test(name: "Emergency fund", targetAmount: 5000)
        let repo = MockTransactionRepository()
        repo.stubbedGoals = [goal]
        let rule = RecurrenceRuleSnapshot.test(startDate: Date(), amount: -200, category: "→ Emergency fund", goalId: goal.id)
        let vm = EditAddTransactionViewModel(editingRule: rule, repo: repo)
        #expect(vm.transactionType == .transfer)

        vm.setTransactionViewModel()
        await vm.waitUntilLoaded()

        #expect(vm.selectedGoal?.id == goal.id)
        #expect(vm.availableTypes.contains(.transfer))
        #expect(vm.buildRecurrenceRuleInput(preserving: rule)?.goalId == goal.id)
    }

    @Test @MainActor func buildRecurrenceRuleInputMatchesFormWhenRecurring() async throws {
        let vm = makeVM()
        vm.transactionName = "Rent"
        vm.amount = 1200
        vm.transactionType = .expense
        vm.selectedCategory = expenseCat()
        vm.isRecurring = true
        vm.recurrenceFrequency = .monthly
        vm.recurrenceInterval = 1

        let ruleInput = try #require(vm.buildRecurrenceRuleInput())
        #expect(ruleInput.frequency == .monthly)
        #expect(ruleInput.interval == 1)
        #expect(ruleInput.amount == -1200)
        #expect(ruleInput.category == "Food")
    }

    @Test @MainActor func saveRecurringTransactionCreatesRuleAndMaterializesFirstOccurrence() async throws {
        let mock = MockTransactionRepository()
        let vm = EditAddTransactionViewModel(repo: mock)
        vm.transactionName = "Rent"
        vm.amount = 1200
        vm.selectedCategory = expenseCat()
        vm.isRecurring = true
        vm.recurrenceFrequency = .monthly

        try await vm.saveRecurringTransaction()

        #expect(mock.addRecurrenceRuleCalls.count == 1)
        #expect(mock.materializeOccurrencesCalls.count == 1)
        let call = mock.materializeOccurrencesCalls[0]
        #expect(call.ruleId == mock.addRecurrenceRuleCalls[0].id)
        #expect(call.inputs.count == 1)
        #expect(call.inputs[0].timestamp == mock.addRecurrenceRuleCalls[0].startDate)
    }
}

// MARK: - Future start (#472)

extension EditAddTransactionViewModelTests {
    private func daysAhead(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: .now)!
    }

    @MainActor
    private func salaryForm(repo: any ITransactionRepository = MockTransactionRepository(), date: Date) -> EditAddTransactionViewModel {
        let vm = EditAddTransactionViewModel(repo: repo)
        vm.transactionName = "Salary"
        vm.amount = 1500
        vm.transactionType = .income
        vm.selectedCategory = incomeCat()
        vm.isRecurring = true
        vm.date = date
        return vm
    }

    @Test @MainActor func futureDateIsValidOnlyWhileRepeating() {
        let vm = salaryForm(date: daysAhead(4))
        #expect(vm.isFormValid)
        #expect(vm.isScheduled)

        vm.isRecurring = false
        #expect(!vm.isFormValid)
        #expect(vm.dateNote == String(localized: "Choose today or an earlier date, or turn on Repeat."))
    }

    @Test @MainActor func futureStartIsCappedAtAYear() {
        let nextYear = Calendar.current.date(byAdding: .year, value: 1, to: .now)!
        let vm = salaryForm(date: nextYear)
        #expect(vm.isFormValid)

        vm.date = Calendar.current.date(byAdding: .day, value: 1, to: nextYear)!
        #expect(!vm.isFormValid)
        #expect(vm.dateNote == String(localized: "Choose a date within the next year."))
    }

    @Test @MainActor func messagesNameTheScheduledDate() {
        let day = daysAhead(4)
        let shown = day.formatted(date: .abbreviated, time: .omitted)
        let vm = salaryForm(date: day)
        #expect(vm.dateNote == String(localized: "It will be recorded on \(shown)."))
        #expect(vm.savedMessage == String(localized: "Scheduled for \(shown)"))

        vm.resetForm()
        #expect(vm.dateNote == nil)
        #expect(vm.savedMessage == String(localized: "Transaction saved"))
    }

    @Test @MainActor func editingATransactionKeepsItsDateRules() {
        let vm = makeVM(editingItem: .test(timestamp: daysAhead(4), amount: -10, category: "Food"))
        vm.date = daysAhead(4)
        #expect(!vm.isFormValid)
        #expect(vm.dateNote == String(localized: "Choose today or an earlier date."))
        #expect(vm.latestDate == .distantFuture)
    }

    @Test @MainActor func savingAFutureStartRecordsNothingYet() async throws {
        let mock = MockTransactionRepository()
        let vm = salaryForm(repo: mock, date: daysAhead(4))

        try await vm.saveRecurringTransaction()

        let rule = try #require(mock.addRecurrenceRuleCalls.first)
        #expect(rule.startDate == vm.date)
        #expect(rule.lastMaterializedDate == nil)
        #expect(mock.materializeOccurrencesCalls.isEmpty)
    }

    /// End to end against the real store: nothing before the day, one row on it, then the cadence.
    @Test @MainActor func futureStartIsRecordedOnceOnItsDay() async throws {
        let schema = Schema([TransactionModel.self, CategoryModel.self, RecurrenceRule.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let actor = TransactionActor(modelContainer: try ModelContainer(for: schema, configurations: [config]))
        let service = RecurrenceMaterializationService()
        let calendar = Calendar.current
        let start = daysAhead(4)
        let vm = salaryForm(repo: actor, date: start)
        // `incomeCat()` lives in another container.
        vm.selectedCategory = nil
        vm.transactionType = .transfer
        vm.selectedGoal = .test(name: "Trip", targetAmount: 1000)
        try await vm.saveRecurringTransaction()

        #expect(try await service.materialize(using: actor, today: .now) == false)
        #expect(try await actor.fetchAll().isEmpty)

        let morning = calendar.startOfDay(for: start)
        #expect(try await service.materialize(using: actor, today: morning))
        #expect(try await service.materialize(using: actor, today: morning) == false)
        #expect(try await actor.fetchAll().map(\.timestamp) == [morning])

        let nextMonth = calendar.date(byAdding: .month, value: 1, to: start)!
        #expect(try await service.materialize(using: actor, today: nextMonth))
        #expect(try await actor.fetchAll().count == 2)
    }
}

extension EditAddTransactionViewModelTests {
    @Test @MainActor func buildRecurrenceRuleInputPreservingKeepsCadenceAndUpdatesTemplate() async throws {
        let originalStart = Date(timeIntervalSince1970: 1_735_689_600) // 2025-01-01
        let existingRule = RecurrenceRuleSnapshot.test(
            frequency: .yearly, interval: 2, startDate: originalStart, amount: -1200, category: "Housing"
        )
        let vm = makeVM()
        vm.transactionName = "Rent (increased)"
        vm.amount = 1500
        vm.selectedCategory = expenseCat()

        let result = try #require(vm.buildRecurrenceRuleInput(preserving: existingRule))
        #expect(result.id == existingRule.id)
        #expect(result.frequency == .yearly)
        #expect(result.interval == 2)
        #expect(result.startDate == originalStart)
        #expect(result.amount == -1500)
        #expect(result.note == "Rent (increased)")
    }
}

// MARK: - Rule-edit mode (#152: recurring rules with no occurrence yet are untappable)

extension EditAddTransactionViewModelTests {
    /// A rule that never linked to a real transaction — the exact shape #152's tester hit — must
    /// still populate a full, saveable form: amount, name, type, currency, cadence and a future
    /// (or past) startDate that isFormValid does not reject.
    @Test @MainActor func initWithRecurrenceRulePopulatesFormFromTemplate() async throws {
        let futureStart = Calendar.current.date(byAdding: .month, value: 1, to: Date())!
        let rule = RecurrenceRuleSnapshot.test(
            frequency: .yearly, interval: 2, startDate: futureStart,
            amount: -1200, note: "Rent", category: "Housing", currencyCode: "GBP"
        )
        let vm = EditAddTransactionViewModel(editingRule: rule, repo: MockTransactionRepository())

        #expect(vm.editingRule?.id == rule.id)
        #expect(vm.editingItem == nil)
        #expect(vm.transactionName == "Rent")
        #expect(vm.amount == 1200)
        #expect(vm.transactionType == .expense)
        #expect(vm.currencyCode == "GBP")
        #expect(vm.isRecurring == true)
        #expect(vm.recurrenceFrequency == .yearly)
        #expect(vm.recurrenceInterval == 2)
        #expect(vm.date == futureStart)
        // A future startDate is exactly what an imported, not-yet-materialized rule has — it must
        // not be rejected the way a hand-typed future date would be. selectedCategory is normally
        // resolved async by setTransactionViewModel() (covered by the fallback test below); set it
        // directly here to isolate this assertion to the date check alone.
        vm.selectedCategory = .test(name: "Housing", systemImage: "house", type: .expense)
        #expect(vm.isFormValid == true)
    }

    /// `RecurrenceRuleSnapshot.test` never sets `categoryModel`, so `categoryId` is nil here —
    /// the same shape as a rule whose import-time category link never resolved. Without the
    /// name+type fallback in `setTransactionViewModel()`, `selectedCategory` stays nil,
    /// `buildInput()` returns nil, and the rule could never be saved (#152's root symptom).
    @Test @MainActor func setTransactionViewModelResolvesRuleCategoryByNameFallback() async throws {
        let repo = MockTransactionRepository()
        repo.stubbedCategories = [expenseCat()]
        let rule = RecurrenceRuleSnapshot.test(startDate: Date(), amount: -50, category: "Food")
        let vm = EditAddTransactionViewModel(editingRule: rule, repo: repo)

        vm.setTransactionViewModel()
        await vm.waitUntilLoaded()

        #expect(vm.selectedCategory?.name == "Food")
        #expect(vm.isFormValid == true)
    }

    /// `saveRuleEdits()` must go through `updateRecurrenceRule`, never `add`/`update` on a
    /// transaction — a rule with no materialized occurrence has no transaction row to touch.
    @Test @MainActor func saveRuleEditsUpdatesTheRuleWithEditedTemplate() async throws {
        let repo = MockTransactionRepository()
        let originalStart = Date(timeIntervalSince1970: 1_735_689_600)
        let rule = RecurrenceRuleSnapshot.test(
            frequency: .monthly, interval: 1, startDate: originalStart, amount: -1200, category: "Housing"
        )
        let vm = EditAddTransactionViewModel(editingRule: rule, repo: repo)
        vm.amount = 1500
        vm.transactionName = "Rent (increased)"
        vm.selectedCategory = expenseCat()

        try await vm.saveRuleEdits(materializationService: RecurrenceMaterializationService())

        #expect(repo.updateRecurrenceRuleCalls.count == 1)
        let call = try #require(repo.updateRecurrenceRuleCalls.first)
        #expect(call.id == rule.id)
        #expect(call.input.amount == -1500)
        #expect(call.input.note == "Rent (increased)")
        // Cadence untouched — same guarantee `buildRecurrenceRuleInput(preserving:)` already gives
        // the "this and future" transaction-edit path.
        #expect(call.input.frequency == .monthly)
        #expect(call.input.startDate == originalStart)
    }
}

// MARK: - Auto-record switch on an existing rule (#471)

extension EditAddTransactionViewModelTests {
    private func date(_ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day))!
    }

    private func makeActor() throws -> TransactionActor {
        let schema = Schema([TransactionModel.self, CategoryModel.self, RecurrenceRule.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return TransactionActor(modelContainer: try ModelContainer(for: schema, configurations: [config]))
    }

    /// A monthly €200 transfer into `goal`, on the 1st since January, paid through `cursor`.
    private func transferRule(into goal: GoalSnapshot, cursor: Date, autoRecord: Bool = false, endDate: Date? = nil) -> RecurrenceRuleInput {
        RecurrenceRuleInput(
            frequency: .monthly, interval: 1, startDate: date(1, 1), endDate: endDate, lastMaterializedDate: cursor,
            autoRecord: autoRecord, amount: -200, note: "", category: "→ Holiday", currencyCode: "EUR", goalId: goal.id
        )
    }

    private func transfer(into goal: GoalSnapshot, on timestamp: Date, amount: Decimal = -200, ruleId: UUID? = nil) -> TransactionInput {
        TransactionInput(
            timestamp: timestamp, amount: amount, note: "", category: "→ Holiday", currencyCode: "EUR",
            goalId: goal.id, recurrenceRuleId: ruleId
        )
    }

    /// The rule-edit sheet for `id`, with the switch turned on.
    @MainActor
    private func switchingOn(_ id: UUID, goal: GoalSnapshot, repo: TransactionActor) async throws -> EditAddTransactionViewModel {
        let rule = try #require(try await repo.fetchRecurrenceRule(id: id))
        let vm = EditAddTransactionViewModel(editingRule: rule, repo: repo)
        vm.selectedGoal = goal
        #expect(!vm.autoRecord)
        vm.autoRecord = true
        return vm
    }

    private func rows(_ repo: TransactionActor) async throws -> [TransactionSnapshot] {
        try await repo.fetchAll().sorted { $0.timestamp < $1.timestamp }
    }

    @Test @MainActor func editingAPlannedOnlyRuleKeepsItPlannedOnly() async throws {
        let rule = RecurrenceRuleSnapshot.test(startDate: date(1, 1), autoRecord: false, amount: -40, category: "Food")
        let repo = MockTransactionRepository()
        let vm = EditAddTransactionViewModel(editingRule: rule, repo: repo)
        vm.selectedCategory = expenseCat()
        vm.amount = 45

        #expect(vm.buildRecurrenceRuleInput(preserving: rule)?.autoRecord == false)
        try await vm.saveRuleEdits(materializationService: RecurrenceMaterializationService())

        #expect(repo.updateRecurrenceRuleCalls.first?.input.autoRecord == false)
        #expect(repo.materializeOccurrencesCalls.isEmpty)
    }

    @Test @MainActor func switchingOnAndRecordingThePastAddsEveryUnrecordedDate() async throws {
        let repo = try makeActor()
        let service = RecurrenceMaterializationService()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(1, 1))
        try await repo.addRecurrenceRule(input)
        let vm = try await switchingOn(input.id, goal: goal, repo: repo)

        let past = try await vm.unrecordedPastDates(materializationService: service, today: date(4, 15))
        #expect(past == [date(2, 1), date(3, 1), date(4, 1)])
        try await vm.saveRuleEdits(materializationService: service, recordPastDates: true, today: date(4, 15))

        let recorded = try await rows(repo)
        #expect(recorded.map(\.timestamp) == past)
        #expect(recorded.allSatisfy { $0.goalId == goal.id && $0.amount == -200 })
        #expect(try await repo.fetchRecurrenceRule(id: input.id)?.autoRecord == true)
    }

    @Test @MainActor func switchingOnAndSkippingThePastStartsFromTheNextDate() async throws {
        let repo = try makeActor()
        let service = RecurrenceMaterializationService()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(1, 1))
        try await repo.addRecurrenceRule(input)
        let vm = try await switchingOn(input.id, goal: goal, repo: repo)

        try await vm.saveRuleEdits(materializationService: service, recordPastDates: false, today: date(4, 15))

        #expect(try await rows(repo).isEmpty)
        let rule = try #require(try await repo.fetchRecurrenceRule(id: input.id))
        #expect(rule.autoRecord)
        #expect(rule.lastMaterializedDate == date(4, 1))

        _ = try await service.materialize(using: repo, today: date(5, 1))
        #expect(try await rows(repo).map(\.timestamp) == [date(5, 1)])
    }

    /// Nothing before today is missing, so there is nothing to ask; today's own date is recorded.
    @Test @MainActor func switchingOnWithNothingMissedRecordsOnlyWhatIsDueToday() async throws {
        let repo = try makeActor()
        let service = RecurrenceMaterializationService()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(3, 1))
        try await repo.addRecurrenceRule(input)
        let vm = try await switchingOn(input.id, goal: goal, repo: repo)

        #expect(try await vm.unrecordedPastDates(materializationService: service, today: date(4, 1)).isEmpty)
        try await vm.saveRuleEdits(materializationService: service, today: date(4, 1))

        #expect(try await rows(repo).map(\.timestamp) == [date(4, 1)])
        #expect(try await repo.fetchRecurrenceRule(id: input.id)?.autoRecord == true)
    }

    @Test @MainActor func switchingOnNeverRecordsAPaymentAlreadyMadeByHand() async throws {
        let repo = try makeActor()
        let service = RecurrenceMaterializationService()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(1, 1))
        try await repo.addRecurrenceRule(input)
        // February paid by hand, a little more than planned and a day late.
        try await repo.add(transfer(into: goal, on: date(2, 2), amount: -205))
        let vm = try await switchingOn(input.id, goal: goal, repo: repo)

        #expect(try await vm.unrecordedPastDates(materializationService: service, today: date(4, 15)) == [date(3, 1), date(4, 1)])
        try await vm.saveRuleEdits(materializationService: service, recordPastDates: true, today: date(4, 15))

        #expect(try await rows(repo).map(\.timestamp) == [date(2, 2), date(3, 1), date(4, 1)])
        // The amount taken from the payment survives the form, which was loaded before it.
        #expect(try await repo.fetchRecurrenceRule(id: input.id)?.amount == -205)
    }

    @Test @MainActor func switchingOnAStoppedRuleAsksNothingAndRecordsNothing() async throws {
        let repo = try makeActor()
        let service = RecurrenceMaterializationService()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(1, 1), endDate: date(3, 15))
        try await repo.addRecurrenceRule(input)
        let vm = try await switchingOn(input.id, goal: goal, repo: repo)

        #expect(try await vm.unrecordedPastDates(materializationService: service, today: date(4, 15)).isEmpty)
    }

    /// A rule switched back to planned-only regenerates nothing, so "this and future" must not
    /// delete its rows.
    @Test @MainActor func thisAndFutureOnAPlannedOnlyRuleKeepsEveryRow() async throws {
        let repo = try makeActor()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(1, 1))
        try await repo.addRecurrenceRule(input)
        try await repo.materializeOccurrences(
            ruleId: input.id,
            inputs: [date(1, 1), date(2, 1), date(3, 1)].map { transfer(into: goal, on: $0, ruleId: input.id) },
            newCursor: date(3, 1)
        )
        let february = try await rows(repo)[1]
        let vm = EditAddTransactionViewModel(editingItem: february, repo: repo)
        vm.selectedGoal = goal
        vm.amount = 250

        try await vm.saveThisAndFuture(
            try #require(vm.buildInput()), ruleId: input.id, materializationService: RecurrenceMaterializationService()
        )

        let after = try await rows(repo)
        #expect(after.map(\.timestamp) == [date(1, 1), date(2, 1), date(3, 1)])
        #expect(after.map(\.amount) == [-200, -250, -200])
        #expect(after[1].recurrenceRuleId == input.id)
        let rule = try #require(try await repo.fetchRecurrenceRule(id: input.id))
        #expect(rule.amount == -250)
        #expect(!rule.autoRecord)
        #expect(rule.lastMaterializedDate == date(3, 1))
    }

    /// A stopped rule regenerates nothing either, even though it was automatic.
    @Test @MainActor func thisAndFutureOnAStoppedAutomaticRuleKeepsEveryRow() async throws {
        let repo = try makeActor()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let input = transferRule(into: goal, cursor: date(1, 1), autoRecord: true, endDate: date(3, 15))
        try await repo.addRecurrenceRule(input)
        try await repo.materializeOccurrences(
            ruleId: input.id,
            inputs: [date(1, 1), date(2, 1), date(3, 1)].map { transfer(into: goal, on: $0, ruleId: input.id) },
            newCursor: date(3, 1)
        )
        let vm = EditAddTransactionViewModel(editingItem: try await rows(repo)[1], repo: repo)
        vm.selectedGoal = goal
        vm.amount = 250

        try await vm.saveThisAndFuture(
            try #require(vm.buildInput()), ruleId: input.id, materializationService: RecurrenceMaterializationService()
        )

        let after = try await rows(repo)
        #expect(after.map(\.timestamp) == [date(1, 1), date(2, 1), date(3, 1)])
        #expect(after.map(\.amount) == [-200, -250, -200])
        #expect(try await repo.fetchRecurrenceRule(id: input.id)?.endDate == date(3, 15))
    }

    @Test @MainActor func autoRecordSwitchShowsOnlyForALiveOutgoingRule() {
        func shows(amount: Decimal, endDate: Date? = nil) -> Bool {
            let rule = RecurrenceRuleSnapshot.test(startDate: date(1, 1), endDate: endDate, amount: amount, category: "Food")
            return EditAddTransactionViewModel(editingRule: rule, repo: MockTransactionRepository()).showsAutoRecordSwitch
        }

        #expect(shows(amount: -40))
        #expect(!shows(amount: 40))
        #expect(!shows(amount: -40, endDate: date(3, 15)))
        #expect(!EditAddTransactionViewModel(repo: MockTransactionRepository()).showsAutoRecordSwitch)
    }

    @Test @MainActor func pastDatesMessageNamesTheCountAndEveryDateOfAShortList() {
        let locale = Locale(identifier: "en_US")
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(locale)
        let dates = [date(2, 1), date(3, 1)]

        let message = EditAddTransactionViewModel.pastDatesMessage(dates, locale: locale)

        #expect(message.contains("2"))
        #expect(dates.allSatisfy { message.contains($0.formatted(format)) })
        #expect(EditAddTransactionViewModel.pastDatesMessage([date(2, 1)], locale: locale).hasPrefix("1 past date is "))
    }

    @Test @MainActor func pastDatesMessageCutsALongListShort() {
        let locale = Locale(identifier: "en_US")
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(locale)
        let dates = (1...7).map { date($0, 1) }

        let message = EditAddTransactionViewModel.pastDatesMessage(dates, locale: locale)

        #expect(message.hasPrefix("7 "))
        #expect(dates.prefix(4).allSatisfy { message.contains($0.formatted(format)) })
        #expect(dates.dropFirst(4).allSatisfy { !message.contains($0.formatted(format)) })
    }

    @Test @MainActor func thisAndFutureOnAnAutomaticRuleStillReplacesLaterRows() async throws {
        let repo = MockTransactionRepository()
        let goal = GoalSnapshot.test(name: "Holiday", targetAmount: 1000)
        let rule = RecurrenceRuleSnapshot.test(startDate: date(1, 1), amount: -200, category: "→ Holiday", goalId: goal.id)
        repo.stubbedRecurrenceRules = [rule]
        let row = TransactionSnapshot.test(timestamp: date(2, 1), amount: -200, category: "→ Holiday", goalId: goal.id, recurrenceRuleId: rule.id)
        let vm = EditAddTransactionViewModel(editingItem: row, repo: repo)
        vm.selectedGoal = goal

        try await vm.saveThisAndFuture(
            try #require(vm.buildInput()), ruleId: rule.id, materializationService: RecurrenceMaterializationService()
        )

        #expect(repo.deleteOccurrencesCalls.map(\.cutoffDate) == [date(2, 1)])
        #expect(repo.updateCalledCount == 0)
    }
}
