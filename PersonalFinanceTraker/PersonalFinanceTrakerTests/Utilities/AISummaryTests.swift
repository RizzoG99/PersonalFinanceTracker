//
//  AISummaryTests.swift
//  PersonalFinanceTrakerTests
//

import Foundation
import Testing
@testable import PersonalFinanceTraker

@MainActor
struct AISummaryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }()
    private let currency = CurrencyService(defaults: UserDefaults(suiteName: "AISummaryTests-currency")!)

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Fixed "today": Oct 10, 2026. Cycle start day 1 → the covered cycles end with September.
    private var now: Date { date(2026, 10, 10) }

    private func tx(_ amount: Decimal, _ category: String, _ day: Date, note: String = "", currencyCode: String = "EUR",
                    goalId: UUID? = nil, ruleId: UUID? = nil) -> TransactionSnapshot {
        TransactionSnapshot.test(timestamp: day, amount: amount, note: note, category: category,
                                 currencyCode: currencyCode, goalId: goalId, recurrenceRuleId: ruleId)
    }

    /// A salary on the first of each month of 2026: what makes those cycles exist.
    private func salaries(_ months: ClosedRange<Int>) -> [TransactionSnapshot] {
        months.map { tx(1850, "Salary", date(2026, $0, 1)) }
    }

    private func outcome(_ transactions: [TransactionSnapshot], categories: [CategorySnapshot] = [],
                         goals: [GoalSnapshot] = [], rules: [RecurrenceRuleSnapshot] = [],
                         now: Date? = nil) -> AISummary.Outcome {
        AISummary.make(transactions: transactions, categories: categories, goals: goals, rules: rules,
                       payCycleStartDay: 1, currencyService: currency, now: now ?? self.now, calendar: calendar)
    }

    private func summary(_ transactions: [TransactionSnapshot], categories: [CategorySnapshot] = [],
                         goals: [GoalSnapshot] = [], rules: [RecurrenceRuleSnapshot] = [],
                         now: Date? = nil) throws -> AISummary {
        let result = outcome(transactions, categories: categories, goals: goals, rules: rules, now: now)
        let ready: AISummary? = if case let .ready(summary) = result { summary } else { nil }
        return try #require(ready)
    }

    private func section(_ summary: AISummary, _ id: AISummary.SectionID,
                         _ choices: AISummaryNameChoices = .init(), masked: Bool = false) -> String {
        summary.sections(choices: choices, masked: masked).first { $0.id == id }?.text ?? ""
    }

    private func money(_ value: Decimal) -> String {
        value.formatted(.currency(code: "EUR").precision(.fractionLength(0)))
    }

    private func amountText(_ value: Decimal) -> String {
        AISummary.amountText(value, currency: "EUR")
    }

    private func goalPlaceholder(_ number: Int) -> String {
        String(localized: "aiSummary.placeholder.goal", defaultValue: "Goal \(number)")
    }

    private var hiddenNamesLine: String {
        String(localized: "aiSummary.request.hidden",
               defaultValue: "Names like 'Category 1' are hidden on purpose: don't ask what they stand for.")
    }

    // MARK: - Cycles

    @Test func partialFirstAndEmptyCyclesAreLeftOut() throws {
        // May starts before the first transaction; July and September have nothing.
        let result = try summary([
            tx(-10, "Groceries", date(2026, 5, 15)),
            tx(-20, "Groceries", date(2026, 6, 5)),
            tx(-30, "Groceries", date(2026, 8, 5)),
        ])
        #expect(result.cycles.map(\.spent) == [20, 30])
        #expect(result.cycles.map(\.name) == [6, 8].map { date(2026, $0, 10).formatted(.dateTime.month(.wide)) })
    }

    @Test func atMostSixCompleteCycles() throws {
        let result = try summary(salaries(1...10))
        #expect(result.cycles.count == 6)
        #expect(result.cycles.first?.name == date(2026, 4, 10).formatted(.dateTime.month(.wide)))
        #expect(result.cycles.last?.name == date(2026, 9, 10).formatted(.dateTime.month(.wide)))
        // The current cycle's salary is in none of them.
        #expect(result.cycles.map(\.income) == Array(repeating: Decimal(1850), count: 6))
    }

    @Test(arguments: [(9, 15), (10, 1), (10, 5)])
    func notYetSaysWhenTheFirstCycleCompletes(month: Int, day: Int) {
        guard case let .notYet(availableFrom) = outcome([tx(-10, "Groceries", date(2026, month, day))]) else {
            Issue.record("expected no complete cycle")
            return
        }
        // Sep 15 and Oct 1 first complete the October cycle; Oct 5 has to wait for November's.
        let expected = (month, day) == (10, 5) ? date(2026, 12, 1, hour: 0) : date(2026, 11, 1, hour: 0)
        #expect(availableFrom == expected)
    }

    @Test func notYetHasNoDateWithoutTransactionsOrWhenItHasPassed() {
        guard case let .notYet(empty) = outcome([]) else {
            Issue.record("expected no complete cycle")
            return
        }
        #expect(empty == nil)
        // March was complete but lies before the six covered cycles, and nothing follows it.
        guard case let .notYet(past) = outcome([tx(-10, "Groceries", date(2026, 3, 1))]) else {
            Issue.record("expected no complete cycle")
            return
        }
        #expect(past == nil)
    }

    @Test func aCycleEndsWhereTheNextStartsWhenDSTSkipsMidnight() throws {
        var havana = Calendar(identifier: .gregorian)
        havana.timeZone = try #require(TimeZone(identifier: "America/Havana"))
        func day(_ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) throws -> Date {
            try #require(havana.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)))
        }
        // March 8 has no midnight there, so that cycle starts at 01:00.
        let result = AISummary.make(
            transactions: try [
                tx(-5, "Groceries", day(3, 1)),
                tx(-20, "Groceries", day(3, 20)),
                tx(-30, "Groceries", day(4, 8, hour: 0, minute: 30)),
            ],
            categories: [], goals: [], rules: [], payCycleStartDay: 8, currencyService: currency,
            now: try day(5, 10), calendar: havana
        )
        guard case let .ready(summary) = result else {
            Issue.record("expected complete cycles")
            return
        }
        #expect(summary.cycles.map(\.spent) == [20, 30])
    }

    @Test func cyclesInTheSameMonthGetDifferentNames() throws {
        // Feb 16 – Mar 15 and Mar 16 – Apr 15 both have their midpoint in March.
        let result = AISummary.make(
            transactions: [tx(-20, "Groceries", date(2026, 2, 16)), tx(-30, "Groceries", date(2026, 3, 20))],
            categories: [], goals: [], rules: [], payCycleStartDay: 16, currencyService: currency,
            now: date(2026, 4, 20), calendar: calendar
        )
        guard case let .ready(summary) = result else {
            Issue.record("expected complete cycles")
            return
        }
        let months = [2, 3, 4].map { date(2026, $0, 10).formatted(.dateTime.month(.wide)) }
        #expect(summary.cycles.map(\.name) == ["\(months[0])–\(months[1])", "\(months[1])–\(months[2])"])
    }

    // MARK: - Amounts

    @Test func amountsRoundToTheNearestTen() {
        let lessThanTen = String(localized: "aiSummary.lessThan", defaultValue: "less than \(money(10))")
        #expect(amountText(0) == money(0))
        #expect(amountText(4) == lessThanTen)
        #expect(amountText(5) == lessThanTen)
        #expect(amountText(Decimal(string: "9.99")!) == lessThanTen)
        #expect(amountText(14) == money(10))
        #expect(amountText(15) == money(20))
        #expect(amountText(-3) == String(localized: "aiSummary.slightlyNegative",
                                         defaultValue: "slightly negative (\(lessThanTen))"))
        #expect(AISummary.amountText(14, currency: "EUR", masked: true) == "••••")
    }

    @Test func sumsBeforeRounding() throws {
        // Rounded one by one the two would make €20.
        let result = try summary([tx(-7, "Groceries", date(2026, 9, 1)), tx(-7, "Groceries", date(2026, 9, 2))])
        #expect(result.cycles[0].spent == 14)
        #expect(section(result, .trend).contains(money(10)))
        #expect(!section(result, .trend).contains(money(20)))
    }

    @Test func convertsThenSumsThenRounds() throws {
        let shopping = [7, 8, 9].map { tx(-140, "Shopping", date(2026, $0, 14), currencyCode: "USD") }
        let result = try summary(salaries(4...9) + shopping)
        let line = try #require(result.categories.first)
        // $420 over six cycles is about €65; left unconverted it would read €70.
        #expect(amountText(line.average) == money(60))
        #expect(result.convertedCurrencies == ["USD"])
    }

    // MARK: - Income

    @Test func linkedPaymentIsRegularEvenInASingleCycle() throws {
        let result = try summary([
            tx(1850, "Salary", date(2026, 9, 1), ruleId: UUID()),
            tx(600, "Bonus", date(2026, 9, 8)),
        ])
        #expect(result.cycles.map(\.otherIncome) == [600])
        #expect(result.cycles[0].showsSplit)
    }

    @Test func similarAmountsInTwoCyclesAreRegular() throws {
        let result = try summary(salaries(8...9))
        #expect(result.cycles.map(\.otherIncome) == [0, 0])
        #expect(result.cycles.map(\.showsSplit) == [false, false])
    }

    @Test func extrasInTheSalaryCategoryAreOtherIncome() throws {
        let result = try summary(salaries(7...9) + [
            tx(100, "Salary", date(2026, 7, 15)),
            tx(1800, "Salary", date(2026, 8, 15)),
        ])
        #expect(result.cycles.map(\.otherIncome) == [100, 1800, 0])
        #expect(result.cycles.map { $0.income - $0.otherIncome } == [1850, 1850, 1850])
        #expect(result.cycles.map(\.income) == [1950, 3650, 1850])
        #expect(result.cycles.map(\.showsSplit) == [true, true, true])
    }

    @Test(arguments: [7, 8, 9], [false, true])
    func onlyTheAmountOutsideTheStreamIsOtherIncome(extraMonth: Int, reversed: Bool) throws {
        let transactions = [
            tx(1850, "Salary", date(2026, 7, 1)),
            tx(1850, "Salary", date(2026, 8, 1)),
            tx(1650, "Salary", date(2026, 9, 1)),
            tx(2100, "Salary", date(2026, extraMonth, 15)),
        ]
        let result = try summary(reversed ? transactions.reversed() : transactions)
        #expect(result.cycles.map(\.otherIncome) == [7, 8, 9].map { $0 == extraMonth ? Decimal(2100) : 0 })
    }

    @Test func twoSalariesAMonthAreBothRegular() throws {
        let second = [7, 8, 9].map { tx(900, "Salary", date(2026, $0, 15)) }
        let result = try summary(salaries(7...9) + second)
        #expect(result.cycles.map(\.otherIncome) == [0, 0, 0])
    }

    @Test func variablePayHasNoSplit() throws {
        let result = try summary([
            tx(1000, "Freelance", date(2026, 7, 1)),
            tx(2000, "Freelance", date(2026, 8, 1)),
            tx(3000, "Freelance", date(2026, 9, 1)),
        ])
        #expect(result.cycles.map(\.otherIncome) == [1000, 2000, 3000])
        #expect(result.cycles.map(\.showsSplit) == [false, false, false])
    }

    // MARK: - Categories

    @Test func emojiAndPlainTextAreOneCategory() throws {
        let categories = [
            CategorySnapshot.test(name: "Groceries", monthlyBudget: 200),
            CategorySnapshot.test(name: "Mum's care", monthlyBudget: 100),
        ]
        let spending = [7, 8, 9].flatMap { month in
            [
                tx(-50, "🛒 Groceries", date(2026, month, 2)),
                tx(-10, "Groceries", date(2026, month, 3)),
                tx(-20, "🧡 Mum's care", date(2026, month, 4)),
                tx(-30, "Mum's care", date(2026, month, 5)),
            ]
        }
        let result = try summary(salaries(7...9) + spending, categories: categories)
        #expect(result.categories.map(\.average) == [60, 50])
        #expect(result.categories.map(\.budget) == [200, 100])
        #expect(result.categories.first?.name.customId == nil)
        #expect(result.customNames.map(\.id) == ["category:\(categories[1].id.uuidString)"])
        #expect(result.customNames.map(\.name) == ["Mum's care"])
    }

    @Test func sameNameAsIncomeAndExpenseStayApart() throws {
        let categories = [
            CategorySnapshot.test(name: "Side", type: .income),
            CategorySnapshot.test(name: "Side", type: .expense),
        ]
        let rules = [
            RecurrenceRuleSnapshot.test(startDate: date(2026, 9, 15), amount: 100, category: "Side"),
            RecurrenceRuleSnapshot.test(startDate: date(2026, 9, 20), amount: -20, category: "Side"),
        ]
        let result = try summary(salaries(9...9), categories: categories, rules: rules)
        #expect(Set(result.customNames.map(\.id)) == Set(categories.map { "category:\($0.id.uuidString)" }))
        #expect(result.customNames.map(\.number) == [1, 2])
    }

    @Test func rareCategoriesAreGroupedWithTheirBudgets() throws {
        let categories = [
            CategorySnapshot.test(name: "Healthcare", monthlyBudget: 100),
            CategorySnapshot.test(name: "Pets", monthlyBudget: 40),
        ]
        let result = try summary(salaries(7...9) + [
            tx(-90, "Healthcare", date(2026, 7, 9)),
            tx(-30, "Pets", date(2026, 7, 10)),
            tx(-30, "Pets", date(2026, 9, 10)),
        ], categories: categories)
        #expect(result.categories.isEmpty)
        let other = try #require(result.otherExpenses)
        #expect(other.average == 50)
        #expect(other.last == 30)
        #expect(other.budgetTotal == 140)
        let text = section(result, .categories)
        #expect(text.contains(String(localized: "aiSummary.categories.other", defaultValue: "Other expenses")))
        #expect(!text.contains("Healthcare"))
    }

    @Test func recurringCategoriesAreNeverGrouped() throws {
        let rules = [RecurrenceRuleSnapshot.test(startDate: date(2026, 11, 1), amount: -30, category: "Internet")]
        let result = try summary(salaries(7...9) + [
            tx(-90, "Utilities", date(2026, 9, 9), ruleId: UUID()),
            tx(-30, "Internet", date(2026, 8, 9)),
        ], rules: rules)
        // A cycle without the category counts 0 in the average.
        #expect(result.categories.map(\.average) == [30, 10])
        #expect(result.categories.map(\.last) == [90, 0])
        #expect(result.otherExpenses == nil)
    }

    @Test(arguments: [
        ([100], nil),
        ([100, 200], .rising),
        ([200, 100], .falling),
        ([100, 105], .stable),
        ([0, 50], .rising),
        ([100, 100, 999, 130, 130], .rising),
        ([100, 100, 999, 105, 105], .stable),
    ] as [([Decimal], AISummary.Trend?)])
    func trendComparesTheNewerCyclesWithTheOlder(perCycle: [Decimal], expected: AISummary.Trend?) throws {
        let months = (10 - perCycle.count)...9
        let spending = zip(months, perCycle).filter { $0.1 > 0 }.map {
            tx(-$0.1, "Utilities", date(2026, $0.0, 9), ruleId: UUID())
        }
        let result = try summary(salaries(months) + spending)
        #expect(result.cycles.count == perCycle.count)
        let line = try #require(result.categories.first)
        #expect(line.trend == expected)
    }

    // MARK: - Planned items

    @Test func finishedRuleIsLeftOut() throws {
        let rule = RecurrenceRuleSnapshot.test(frequency: .yearly, startDate: date(2025, 1, 5),
                                               endDate: date(2026, 12, 1), amount: -100, category: "Other")
        #expect(try summary(salaries(9...9), rules: [rule]).planned.isEmpty)
    }

    @Test func everyTwoYearsRuleHasADate() throws {
        let rule = RecurrenceRuleSnapshot.test(frequency: .yearly, interval: 2, startDate: date(2026, 1, 5),
                                               amount: -100, category: "Other")
        let result = try summary(salaries(9...9), rules: [rule])
        #expect(result.planned.map(\.nextDue) == [date(2028, 1, 5)])
    }

    private func forecastRent() -> RecurrenceRuleSnapshot {
        RecurrenceRuleSnapshot.test(startDate: date(2026, 9, 12), lastMaterializedDate: date(2026, 9, 12),
                                    autoRecord: false, amount: -800, note: "Rent", category: "Rent/Mortgage")
    }

    @Test func earlyPaymentMovesTheDueDate() throws {
        let rule = forecastRent()
        let unpaid = try summary(salaries(9...9), rules: [rule])
        #expect(unpaid.planned.map(\.nextDue) == [date(2026, 10, 12)])

        let paid = try summary(salaries(9...9) + [tx(-800, "Rent/Mortgage", date(2026, 10, 9), note: "Rent")],
                               rules: [rule])
        #expect(paid.planned.map(\.nextDue) == [date(2026, 11, 12)])
    }

    @Test func otherRulesAndCurrenciesNeitherCountNorMoveTheDueDate() throws {
        let other = UUID()
        let payments = [date(2026, 9, 12), date(2026, 10, 9)].flatMap { day in
            [
                tx(-800, "Rent/Mortgage", day, note: "Rent", currencyCode: "USD"),
                tx(-800, "Rent/Mortgage", day, note: "Rent", ruleId: other),
            ]
        }
        let result = try summary(salaries(9...9) + payments, rules: [forecastRent()])
        #expect(result.planned.map(\.nextDue) == [date(2026, 10, 12)])
        #expect(result.planned.map(\.inAverages) == [false])
    }

    @Test(arguments: [(100, 100, 100), (100, 110, 108)] as [(Decimal, Decimal, Decimal)])
    func aPaymentBelongsToTheRuleThatWasDue(january: Decimal, july: Decimal, paid: Decimal) throws {
        let rules = [
            RecurrenceRuleSnapshot.test(frequency: .yearly, startDate: date(2026, 1, 10), amount: -january,
                                        note: "Car insurance", category: "Car Maintenance"),
            RecurrenceRuleSnapshot.test(frequency: .yearly, startDate: date(2025, 7, 10), amount: -july,
                                        note: "Car insurance", category: "Car Maintenance"),
        ]
        let result = try summary([
            tx(1850, "Salary", date(2025, 10, 1)),
            tx(-paid, "Car Maintenance", date(2026, 1, 10), note: "Car insurance"),
        ], rules: rules, now: date(2026, 4, 10))
        // July 2026 comes first, and only it has no payment.
        #expect(result.planned.map(\.nextDue) == [date(2026, 7, 10), date(2027, 1, 10)])
        #expect(result.planned.map(\.inAverages) == [false, true])
    }

    @Test func paymentBeforeADetectedRulesStartCounts() throws {
        let rule = RecurrenceRuleSnapshot.test(startDate: date(2026, 9, 5), lastMaterializedDate: date(2026, 9, 5),
                                               amount: -11, note: "Spotify", category: "Music")
        let result = try summary(salaries(6...9) + [tx(-11, "Music", date(2026, 6, 5), note: "Spotify")], rules: [rule])
        #expect(result.planned.map(\.inAverages) == [true])
        #expect(!section(result, .planned).contains(
            String(localized: "aiSummary.planned.notInAverages", defaultValue: "not included in the averages")
        ))
    }

    // MARK: - Goals

    @Test func goalTransfersAreSavedNotSpent() throws {
        let goal = GoalSnapshot.test(name: "Japan", targetAmount: 1500, deadline: date(2027, 6, 1))
        let transfers = [date(2026, 8, 3), date(2026, 9, 3), date(2026, 10, 3), date(2026, 11, 3)].map {
            tx(-50, "→ Japan", $0, goalId: goal.id)
        }
        let result = try summary(salaries(8...9) + transfers, goals: [goal])
        #expect(result.cycles.map(\.spent) == [0, 0])
        #expect(result.cycles.map(\.saved) == [1850, 1850])
        // The November transfer hasn't happened yet.
        #expect(result.goals.map(\.saved) == [150])
        #expect(result.goals.map(\.target) == [1500])
        #expect(result.goals.first?.deadline == date(2027, 6, 1))
        #expect(result.categories.isEmpty)
    }

    // MARK: - Names

    private func rentRule(id: UUID = UUID(), note: String = "Bonifico Mario Rossi affitto") -> RecurrenceRuleSnapshot {
        RecurrenceRuleSnapshot.test(id: id, startDate: date(2026, 11, 1), amount: -800, note: note,
                                    category: "Rent/Mortgage")
    }

    @Test func noteIsAddedOnlyOnRequest() throws {
        let result = try summary(salaries(9...9), rules: [rentRule()])
        // Built-in category only: there is a note to show but no name to hide.
        #expect(result.customNames.isEmpty)
        #expect(result.recurringNotes.map(\.note) == ["Bonifico Mario Rossi affitto"])
        #expect(!result.text(choices: .init()).contains("Mario Rossi"))

        let choices = AISummaryNameChoices(shownNotes: Set(result.recurringNotes.map(\.id)))
        #expect(section(result, .planned, choices).contains("(Bonifico Mario Rossi affitto)"))
    }

    @Test func onlyWordsWithoutNumbersAreShareable() throws {
        let rules = [
            rentRule(note: "Netflix 12/05 *1234 €9,99 family"),
            rentRule(note: "123 456"),
        ]
        let result = try summary(salaries(9...9), rules: rules)
        #expect(result.recurringNotes.map(\.note) == ["Netflix family"])
        #expect(result.planned.compactMap(\.noteId).count == 1)
        let text = result.text(choices: .init(shownNotes: Set(result.recurringNotes.map(\.id))))
        #expect(text.contains("(Netflix family)"))
        #expect(!text.contains("1234"))
    }

    @Test func editedNoteNeedsANewApproval() throws {
        let id = UUID()
        let before = try summary(salaries(9...9), rules: [rentRule(id: id)])
        let choices = AISummaryNameChoices(shownNotes: Set(before.recurringNotes.map(\.id)))

        let after = try summary(salaries(9...9), rules: [rentRule(id: id, note: "Affitto Luigi Bianchi")])
        #expect(after.recurringNotes.map(\.id) != before.recurringNotes.map(\.id))
        #expect(!after.text(choices: choices).contains("Bianchi"))
    }

    @Test func hiddenGoalNameAppearsNowhere() throws {
        // Renamed since: the rule and its transfers still carry the old "→ name".
        let goal = GoalSnapshot.test(name: "New lawyer", targetAmount: 1500)
        let rules = [
            RecurrenceRuleSnapshot.test(startDate: date(2026, 11, 3), amount: -50, category: "→ Divorce lawyer",
                                        goalId: goal.id),
            rentRule(note: "Fee for new lawyer"),
        ]
        let result = try summary(salaries(9...9) + [tx(-50, "→ Divorce lawyer", date(2026, 9, 3), goalId: goal.id)],
                                 goals: [goal], rules: rules)
        let choices = AISummaryNameChoices(hidden: ["goal:\(goal.id.uuidString)"],
                                           shownNotes: Set(result.recurringNotes.map(\.id)))
        let text = result.text(choices: choices)
        #expect(!text.localizedCaseInsensitiveContains("lawyer"))
        #expect(text.contains("(Fee for \(goalPlaceholder(1)))"))
        #expect(section(result, .planned, choices).contains(
            String(localized: "aiSummary.planned.transfer", defaultValue: "Transfer to \(goalPlaceholder(1))")
        ))
        #expect(section(result, .goals, choices).contains(goalPlaceholder(1)))
    }

    @Test(arguments: [("Smith & Jones", "Fee for Smith & Jones"), ("Casa 2027", "Rata Casa 2027")])
    func hiddenNameIsFoundInANoteThatLostSomeOfItsWords(name: String, note: String) throws {
        let goal = GoalSnapshot.test(name: name, targetAmount: 1500)
        let result = try summary(salaries(9...9), goals: [goal], rules: [rentRule(note: note)])
        let text = result.text(choices: .init(hidden: Set(result.customNames.map(\.id)),
                                              shownNotes: Set(result.recurringNotes.map(\.id))))
        #expect(!text.contains("Smith") && !text.contains("Jones") && !text.contains("Casa"))
        #expect(section(result, .planned, .init(hidden: Set(result.customNames.map(\.id)),
                                                shownNotes: Set(result.recurringNotes.map(\.id))))
            .contains("\(goalPlaceholder(1)))"))
    }

    @Test func placeholderNumberDoesNotDependOnWhatElseIsHidden() throws {
        let first = GoalSnapshot.test(name: "Alpha", targetAmount: 100, createdAt: date(2026, 1, 1))
        let second = GoalSnapshot.test(name: "Bravo", targetAmount: 100, createdAt: date(2026, 2, 1))
        let result = try summary(salaries(9...9), goals: [second, first])
        #expect(result.customNames.map(\.name) == ["Alpha", "Bravo"])
        #expect(result.customNames.map(\.number) == [1, 2])

        let one = section(result, .goals, .init(hidden: ["goal:\(second.id.uuidString)"]))
        #expect(one.contains("Alpha") && one.contains(goalPlaceholder(2)) && !one.contains("Bravo"))

        let both = section(result, .goals, .init(hidden: Set(result.customNames.map(\.id))))
        #expect(both.contains(goalPlaceholder(1)) && both.contains(goalPlaceholder(2)))
        #expect(!both.contains("Alpha") && !both.contains("Bravo"))
    }

    // MARK: - Text

    @Test func hiddenNamesAndConversionsAreSaidOnlyWhenTheyHappen() throws {
        let goal = GoalSnapshot.test(name: "Japan", targetAmount: 1500)
        let plain = try summary(salaries(9...9), goals: [goal])
        let converted = String(localized: "aiSummary.summary.converted",
                               defaultValue: "Includes amounts converted from \("USD") at indicative rates.")
        #expect(!section(plain, .request).contains(hiddenNamesLine))
        #expect(!section(plain, .request, .init(hidden: ["goal:gone"])).contains(hiddenNamesLine))
        #expect(section(plain, .request, .init(hidden: ["goal:\(goal.id.uuidString)"])).contains(hiddenNamesLine))
        #expect(!section(plain, .summary).contains(converted))

        let foreign = try summary(salaries(9...9) + [tx(-10, "Groceries", date(2026, 9, 2), currencyCode: "USD")])
        #expect(section(foreign, .summary).contains(converted))
    }

    private func everything() throws -> AISummary {
        let goal = GoalSnapshot.test(name: "Japan", targetAmount: 1500)
        let rent = rentRule()
        return try summary(salaries(7...9) + [
            tx(-800, "Rent/Mortgage", date(2026, 9, 2), ruleId: rent.id),
            tx(-90, "Healthcare", date(2026, 8, 2)),
            tx(-50, "→ Japan", date(2026, 9, 3), goalId: goal.id),
        ], categories: [CategorySnapshot.test(name: "Healthcare", monthlyBudget: 100)], goals: [goal], rules: [rent])
    }

    @Test func maskedSectionsHoldNoAmount() throws {
        let result = try everything()
        let symbol = money(0).filter { !$0.isNumber && !$0.isWhitespace }
        for id in [AISummary.SectionID.trend, .categories, .planned, .goals] {
            let text = section(result, id, masked: true)
            #expect(text.contains("••••"), "\(id)")
            #expect(!text.contains(symbol), "\(id): \(text)")
        }
        #expect(!section(result, .request, masked: true).contains(symbol))
    }

    @Test func textIsTheUnmaskedSectionsJoined() throws {
        let result = try everything()
        let sections = result.sections(choices: .init(), masked: false)
        #expect(sections.map(\.id) == [.request, .summary, .trend, .categories, .planned, .goals])
        #expect(result.text(choices: .init()) == sections.map(\.text).joined(separator: "\n\n"))
    }

    @Test func shareRequestCarriesTheCopiedText() throws {
        let text = try everything().text(choices: .init())
        #expect(TransactionsShareRequest(text: text).item as? String == text)
    }

    // MARK: - Remembered choices

    @Test func storeKeepsChoicesUntilRemoved() throws {
        let suite = "AISummaryTests-store"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(AISummaryNameStore.load(defaults: defaults)?.knownNames == nil)

        let choices = AISummaryNameChoices(hidden: ["goal:a"], shownNotes: ["b"])
        AISummaryNameStore.save(.init(choices: choices, knownNames: ["goal:a", "goal:c"]), defaults: defaults)
        let saved = try #require(AISummaryNameStore.load(defaults: defaults))
        #expect(saved.choices == choices)
        #expect(saved.knownNames == ["goal:a", "goal:c"])

        AISummaryNameStore.removeAll(defaults: defaults)
        #expect(AISummaryNameStore.load(defaults: defaults)?.knownNames == nil)
    }
}
