//
//  AISummary.swift
//  PersonalFinanceTraker
//

import CryptoKit
import Foundation

/// The summary to paste into an AI chat (#510): the figures of the last complete pay cycles,
/// and their text for the names the user chose to show. Figures are unrounded, in base
/// currency; rounding happens only when the text is written.
struct AISummary {
    enum Outcome { case ready(AISummary); case notYet(availableFrom: Date?) }

    /// A name the user wrote, which can be hidden.
    struct CustomName: Identifiable, Equatable {
        enum Kind { case category, goal }
        let id: String          // "category:<UUID>", "goal:<UUID>", or "categoryName:<type>:<name without emoji>" when no CategoryModel matches
        let name: String        // as displayed
        let kind: Kind
        let number: Int         // per kind, 1-based, position in `customNames`; does not depend on what is hidden
    }
    /// A recurring item whose note can be added on request.
    struct RecurringNote: Identifiable, Equatable {
        let id: String          // SHA-256 hex of "<rule UUID>|<note>": an edited note is a new, unapproved one
        let note: String        // shareable form
        let itemLabel: String   // "<category> · <cadence>", no amount
    }
    /// A category or goal name as it goes in the text; `customId` nil for built-in names.
    struct Name { let display: String; let customId: String? }
    struct Cycle { let name: String; let income, otherIncome, spent, saved: Decimal; let showsSplit: Bool }
    enum Trend { case rising, falling, stable }
    struct CategoryLine { let name: Name; let average, last: Decimal; let trend: Trend?; let budget: Decimal? }
    struct OtherExpenses { let average, last: Decimal; let budgetTotal: Decimal? }
    struct PlannedLine {
        let name: Name; let isGoal: Bool; let noteId: String?
        let cadence: String; let amount: Decimal; let nextDue: Date; let inAverages: Bool
    }
    struct GoalLine { let name: Name; let saved, target: Decimal; let deadline: Date? }

    let cycles: [Cycle]; let categories: [CategoryLine]; let otherExpenses: OtherExpenses?
    let planned: [PlannedLine]; let goals: [GoalLine]
    let baseCurrency: String; let convertedCurrencies: [String]
    let customNames: [CustomName]; let recurringNotes: [RecurringNote]

    private static let maxCycles = 6

    static func make(transactions: [TransactionSnapshot], categories: [CategorySnapshot], goals: [GoalSnapshot],
                     rules: [RecurrenceRuleSnapshot], payCycleStartDay: Int, currencyService: CurrencyService,
                     now: Date = .now, calendar: Calendar = .current) -> Outcome {
        guard let first = transactions.map(\.timestamp).min() else { return .notYet(availableFrom: nil) }
        let firstDay = calendar.startOfDay(for: first)
        let currentStart = PayCycleService.financialMonthStart(for: now, startDay: payCycleStartDay, calendar: calendar)

        // Each cycle ends where the next one starts. `startOfDay`: where DST skips midnight
        // (e.g. Havana) a start can be at 01:00, and that clock time must not reach the others.
        func cycleStart(monthsBack: Int) -> Date? {
            calendar.date(byAdding: .month, value: -monthsBack, to: currentStart).map(calendar.startOfDay(for:))
        }
        // Oldest first. A cycle counts when recording had started by its first day and it has data.
        let periods: [Period] = (1...maxCycles).reversed().compactMap { offset in
            guard let start = cycleStart(monthsBack: offset), start >= firstDay,
                  let end = cycleStart(monthsBack: offset - 1),
                  transactions.contains(where: { $0.timestamp >= start && $0.timestamp < end }) else { return nil }
            return (start, end)
        }

        guard !periods.isEmpty else {
            var start = PayCycleService.financialMonthStart(for: firstDay, startDay: payCycleStartDay, calendar: calendar)
            if start < firstDay { start = calendar.date(byAdding: .month, value: 1, to: start) ?? start }
            let available = calendar.date(byAdding: .month, value: 1, to: start)
            return .notYet(availableFrom: available.flatMap { $0 > now ? $0 : nil })
        }

        let builder = Builder(transactions: transactions, categories: categories, goals: goals, rules: rules,
                              currencyService: currencyService, periods: periods, now: now, calendar: calendar)
        return .ready(builder.build())
    }
}

// MARK: - Figures

private extension AISummary {
    typealias Period = (start: Date, end: Date)

    /// One category identity, for grouping, budgets, planned items and hiding.
    struct Category {
        let key: String
        let storedName: String
        let budget: Decimal?

        private static let builtInNames = Set(TransactionCategory.defaultCategories.map(\.label))

        var name: Name {
            let stripped = storedName.removingLeadingEmoji
            return Self.builtInNames.contains(stripped)
                ? Name(display: stripped.localizedCategoryDisplay, customId: nil)
                : Name(display: stripped, customId: key)
        }
    }

    /// Custom names in the order they are first listed, numbered per kind.
    struct NameList {
        private(set) var names: [CustomName] = []

        mutating func add(_ name: Name, kind: CustomName.Kind) {
            guard let id = name.customId, !names.contains(where: { $0.id == id }) else { return }
            let number = names.filter { $0.kind == kind }.count + 1
            names.append(CustomName(id: id, name: name.display, kind: kind, number: number))
        }
    }

    struct Builder {
        let transactions: [TransactionSnapshot]
        let categories: [CategorySnapshot]
        let goals: [GoalSnapshot]
        let rules: [RecurrenceRuleSnapshot]
        let currencyService: CurrencyService
        let periods: [Period]
        let now: Date
        let calendar: Calendar

        func build() -> AISummary {
            let amounts = transactions.map { currencyService.convertToBase($0.amount, from: $0.currencyCode) }
            let cycleOf: [Int?] = transactions.map { tx in
                periods.firstIndex { tx.timestamp >= $0.start && tx.timestamp < $0.end }
            }
            let identities = transactions.map {
                category(id: $0.categoryId, text: $0.category, isExpense: $0.amount < 0)
            }
            let activeRules = rules.filter { $0.amount != 0 && $0.isActive(asOf: now) }
            var names = NameList()

            let cycles = makeCycles(amounts: amounts, cycleOf: cycleOf, identities: identities)

            let (lines, other) = makeCategories(amounts: amounts, cycleOf: cycleOf,
                                                identities: identities, activeRules: activeRules)
            for line in lines { names.add(line.name, kind: .category) }

            let payments = paymentsByRule(activeRules, identities: identities)
            var listed: [(rule: RecurrenceRuleSnapshot, amount: Decimal, due: Date, inAverages: Bool)] = []
            for rule in activeRules {
                let own = payments[rule.id] ?? []
                guard let due = nextDue(rule, payments: own.map { transactions[$0] }) else { continue }
                listed.append((
                    rule: rule,
                    amount: currencyService.convertToBase(rule.amount, from: rule.currencyCode),
                    due: due,
                    inAverages: rule.goalId != nil || own.contains { cycleOf[$0] != nil }
                ))
            }
            // Soonest first, then biggest.
            listed.sort { a, b in
                if a.due != b.due { return a.due < b.due }
                if abs(a.amount) != abs(b.amount) { return abs(a.amount) > abs(b.amount) }
                return a.rule.id.uuidString < b.rule.id.uuidString
            }

            var planned: [PlannedLine] = []
            var notes: [RecurringNote] = []
            for item in listed {
                let rule = item.rule
                let cadence = rule.frequency.cadenceLabel(interval: rule.interval)
                let name: Name
                var noteId: String?
                if let goalId = rule.goalId {
                    // Never the stored "→ name" text: it goes stale and would escape hiding.
                    let goal = goals.first { $0.id == goalId }
                    name = Name(display: goal?.name ?? "", customId: goal.map { AISummary.goalKey($0.id) })
                } else {
                    name = category(id: rule.categoryId, text: rule.category, isExpense: rule.amount < 0).name
                    names.add(name, kind: .category)
                    let note = AISummary.shareable(rule.note)
                    if !note.isEmpty {
                        let id = AISummary.noteId(rule)
                        noteId = id
                        notes.append(RecurringNote(id: id, note: note, itemLabel: "\(name.display) · \(cadence)"))
                    }
                }
                planned.append(PlannedLine(name: name, isGoal: rule.goalId != nil, noteId: noteId, cadence: cadence,
                                           amount: item.amount, nextDue: item.due, inAverages: item.inAverages))
            }

            let goalLines = goals
                .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
                .map { goal -> GoalLine in
                    let saved = transactions.indices
                        .filter { transactions[$0].goalId == goal.id && transactions[$0].timestamp <= now }
                        .reduce(Decimal(0)) { $0 + abs(amounts[$1]) }
                    return GoalLine(name: Name(display: goal.name, customId: AISummary.goalKey(goal.id)),
                                    saved: saved, target: goal.targetAmount, deadline: goal.deadline)
                }
            for line in goalLines { names.add(line.name, kind: .goal) }

            let goalIds = Set(goals.map(\.id))
            var currencies: Set<String> = []
            for (index, tx) in transactions.enumerated() {
                let isGoalTransfer = tx.timestamp <= now && tx.goalId.map { goalIds.contains($0) } == true
                if cycleOf[index] != nil || isGoalTransfer { currencies.insert(tx.currencyCode) }
            }
            currencies.formUnion(listed.map(\.rule.currencyCode))
            // An unknown code is left unconverted, so it must not be announced as converted.
            let converted = currencies
                .filter { $0 != currencyService.baseCurrency && currencyService.supportedCurrencies.contains($0) }
                .sorted()

            return AISummary(cycles: cycles, categories: lines, otherExpenses: other, planned: planned,
                             goals: goalLines, baseCurrency: currencyService.baseCurrency,
                             convertedCurrencies: converted, customNames: names.names, recurringNotes: notes)
        }

        // `TransactionSnapshot.ID` is SwiftData's `PersistentIdentifier`, named so this file needs no SwiftData.
        func category(id: TransactionSnapshot.ID?, text: String, isExpense: Bool) -> Category {
            let type: TransactionType = isExpense ? .expense : .income
            let name = (text.isEmpty ? "Other" : text).removingLeadingEmoji
            var match = id.flatMap { id in categories.first { $0.persistentId == id } }
            if match == nil {
                let sameName = categories.filter { $0.type == type.rawValue && $0.name.removingLeadingEmoji == name }
                if sameName.count == 1 { match = sameName[0] }
            }
            guard let match else {
                return Category(key: "categoryName:\(type.rawValue):\(name)", storedName: name, budget: nil)
            }
            return Category(key: "category:\(match.id.uuidString)", storedName: match.name,
                            budget: match.monthlyBudget.flatMap { $0 > 0 ? $0 : nil })
        }

        // MARK: Income and savings

        func makeCycles(amounts: [Decimal], cycleOf: [Int?], identities: [Category]) -> [Cycle] {
            var income = [Decimal](repeating: 0, count: periods.count)
            var spent = income
            var recurring = income
            var unlinked: [String: [IncomePayment]] = [:]

            for (index, tx) in transactions.enumerated() {
                guard let cycle = cycleOf[index] else { continue }
                let amount = amounts[index]
                if amount > 0 {
                    income[cycle] += amount
                    if tx.recurrenceRuleId != nil {
                        recurring[cycle] += amount
                    } else {
                        unlinked[identities[index].key, default: []]
                            .append(IncomePayment(cycle: cycle, date: tx.timestamp, amount: amount))
                    }
                } else if amount < 0, tx.goalId == nil {
                    spent[cycle] -= amount
                }
            }
            for payments in unlinked.values {
                for payment in recurringPayments(payments) { recurring[payment.cycle] += payment.amount }
            }

            let other = periods.indices.map { income[$0] - recurring[$0] }
            let showsSplit = recurring.contains { $0 > 0 } && other.contains { $0 > 0 }
            var names = periods.map { MonthlyRecap.cycleName(start: $0.start, end: $0.end, calendar: calendar) }
            // Two cycles that start mid-month can have most of their days in the same month.
            if Set(names).count < names.count {
                names = periods.map { period in
                    [period.start, period.end.addingTimeInterval(-1)]
                        .map { $0.formatted(.dateTime.month(.wide)) }
                        .joined(separator: "–")
                }
            }
            return periods.indices.map { index in
                Cycle(name: names[index], income: income[index], otherIncome: other[index], spent: spent[index],
                      saved: income[index] - spent[index], showsSplit: showsSplit)
            }
        }

        /// The payments that belong to a stream of similar amounts found in most cycles.
        func recurringPayments(_ payments: [IncomePayment]) -> [IncomePayment] {
            // Sorted so that the result doesn't depend on the input order, and ties go to the earliest.
            var unused = payments.sorted { ($0.date, $0.amount) < ($1.date, $1.amount) }
            var result: [IncomePayment] = []

            while true {
                var best: (members: [Int], distance: Decimal)?
                for (seedIndex, seed) in unused.enumerated() {
                    var members = [seedIndex]
                    var distance = Decimal(0)
                    for cycle in periods.indices where cycle != seed.cycle {
                        let closest = unused.indices
                            .filter { unused[$0].cycle == cycle && similar(unused[$0].amount, seed.amount) }
                            .min { abs(unused[$0].amount - seed.amount) < abs(unused[$1].amount - seed.amount) }
                        guard let closest else { continue }
                        members.append(closest)
                        distance += abs(unused[closest].amount - seed.amount)
                    }
                    let isBetter = best.map {
                        members.count > $0.members.count || (members.count == $0.members.count && distance < $0.distance)
                    } ?? true
                    if isBetter { best = (members, distance) }
                }
                guard let best, best.members.count >= 2, best.members.count * 2 > periods.count else { return result }
                result += best.members.map { unused[$0] }
                for index in best.members.sorted(by: >) { unused.remove(at: index) }
            }
        }

        func similar(_ a: Decimal, _ b: Decimal) -> Bool {
            RecurrenceDetector.isSameAmount(min(a, b), max(a, b))
        }

        // MARK: Spending by category

        func makeCategories(amounts: [Decimal], cycleOf: [Int?], identities: [Category],
                            activeRules: [RecurrenceRuleSnapshot]) -> ([CategoryLine], OtherExpenses?) {
            struct Spending {
                let category: Category
                var perCycle: [Decimal]
                var count = 0
                var isLinked = false
            }
            var byKey: [String: Spending] = [:]
            for (index, tx) in transactions.enumerated() {
                guard let cycle = cycleOf[index], amounts[index] < 0, tx.goalId == nil else { continue }
                let category = identities[index]
                var spending = byKey[category.key]
                    ?? Spending(category: category, perCycle: [Decimal](repeating: 0, count: periods.count))
                spending.perCycle[cycle] -= amounts[index]
                spending.count += 1
                if tx.recurrenceRuleId != nil { spending.isLinked = true }
                byKey[category.key] = spending
            }

            let ruleKeys = Set(activeRules.filter { $0.amount < 0 && $0.goalId == nil }
                .map { category(id: $0.categoryId, text: $0.category, isExpense: true).key })
            let count = Decimal(periods.count)

            var named: [Spending] = []
            var grouped: [Spending] = []
            for spending in byKey.values {
                if spending.isLinked || ruleKeys.contains(spending.category.key) || spending.count > 2 {
                    named.append(spending)
                } else {
                    grouped.append(spending)
                }
            }

            func total(_ spending: Spending) -> Decimal { spending.perCycle.reduce(0, +) }
            named.sort { a, b in
                if total(a) != total(b) { return total(a) > total(b) }
                return (a.category.storedName, a.category.key) < (b.category.storedName, b.category.key)
            }
            let lines = named.map { spending in
                CategoryLine(name: spending.category.name, average: total(spending) / count,
                             last: spending.perCycle.last ?? 0, trend: trend(spending.perCycle),
                             budget: spending.category.budget)
            }

            guard !grouped.isEmpty else { return (lines, nil) }
            let budgets = grouped.compactMap(\.category.budget)
            let other = OtherExpenses(
                average: grouped.reduce(Decimal(0)) { $0 + total($1) } / count,
                last: grouped.reduce(Decimal(0)) { $0 + ($1.perCycle.last ?? 0) },
                budgetTotal: budgets.isEmpty ? nil : budgets.reduce(0, +)
            )
            return (lines, other)
        }

        /// The newer half of the cycles against the older half; the middle one of an odd count is left out.
        func trend(_ perCycle: [Decimal]) -> Trend? {
            let half = perCycle.count / 2
            guard half > 0 else { return nil }
            let older = perCycle.prefix(half).reduce(0, +) / Decimal(half)
            let newer = perCycle.suffix(half).reduce(0, +) / Decimal(half)
            let threshold = max(Decimal(10), older / 10)
            if newer - older > threshold { return .rising }
            if older - newer > threshold { return .falling }
            return .stable
        }

        // MARK: Planned items

        /// Indices of each rule's payments. An unlinked payment belongs to one rule at most.
        func paymentsByRule(_ activeRules: [RecurrenceRuleSnapshot], identities: [Category]) -> [UUID: [Int]] {
            var result: [UUID: [Int]] = [:]
            for (index, tx) in transactions.enumerated() {
                if let ruleId = tx.recurrenceRuleId {
                    result[ruleId, default: []].append(index)
                    continue
                }
                let key = RecurrenceDetector.commitmentKey(goalId: tx.goalId, note: tx.note)
                let owner = activeRules
                    .filter { rule in
                        guard (tx.amount < 0) == (rule.amount < 0),
                              tx.currencyCode == rule.currencyCode,
                              RecurrenceDetector.isSameAmount(tx.amount, rule.amount),
                              key == RecurrenceDetector.commitmentKey(goalId: rule.goalId, note: rule.note)
                        else { return false }
                        // Without a note, only the category tells two payments apart. A transfer
                        // is told by its goal: its category text can hold the goal's old name.
                        guard key.goalId == nil, key.note.isEmpty else { return true }
                        let ruleCategory = category(id: rule.categoryId, text: rule.category, isExpense: rule.amount < 0)
                        return identities[index].key == ruleCategory.key
                    }
                    .map { rule in
                        (outsideWindow: isDue(rule, near: tx.timestamp) ? 0 : 1,
                         distance: abs(tx.amount - rule.amount), id: rule.id.uuidString, rule: rule.id)
                    }
                    .min { ($0.outsideWindow, $0.distance, $0.id) < ($1.outsideWindow, $1.distance, $1.id) }
                if let owner { result[owner.rule, default: []].append(index) }
            }
            return result
        }

        func isDue(_ rule: RecurrenceRuleSnapshot, near date: Date) -> Bool {
            let window = RecurrenceDetector.matchWindow(rule.frequency, rule.interval)
            return RecurrenceOccurrenceCalculator.occurrenceDates(
                frequency: rule.frequency, interval: rule.interval, startDate: rule.startDate,
                ruleEndDate: rule.endDate, since: nil, through: date.addingTimeInterval(window), calendar: calendar
            ).contains { abs($0.timeIntervalSince(date)) <= window }
        }

        /// Nil when the rule has no date left.
        func nextDue(_ rule: RecurrenceRuleSnapshot, payments: [TransactionSnapshot]) -> Date? {
            var since = max(now, rule.lastMaterializedDate ?? now)
            if !rule.autoRecord, rule.amount < 0,
               let paid = RecurrenceDetector.paidThrough(rule: rule, transactions: payments, today: now, calendar: calendar) {
                since = max(since, paid.cursor)
            }
            // One cycle more than the rule's own, however long it is.
            let step: (unit: Calendar.Component, value: Int) = switch rule.frequency {
            case .weekly: (.day, (rule.interval + 1) * 7)
            case .monthly: (.month, rule.interval + 1)
            case .yearly: (.year, rule.interval + 1)
            }
            guard let through = calendar.date(byAdding: step.unit, value: step.value, to: max(since, rule.startDate))
            else { return nil }
            return RecurrenceOccurrenceCalculator.occurrenceDates(
                frequency: rule.frequency, interval: rule.interval, startDate: rule.startDate,
                ruleEndDate: rule.endDate, since: since, through: through, calendar: calendar
            ).first
        }
    }

    struct IncomePayment {
        let cycle: Int
        let date: Date
        let amount: Decimal
    }

    static func goalKey(_ id: UUID) -> String { "goal:\(id.uuidString)" }

    /// The note's words that hold a letter and no digit: dates, amounts and card numbers never leave.
    static func shareable(_ note: String) -> String {
        note.split(whereSeparator: \.isWhitespace)
            .filter { $0.contains(where: \.isLetter) && !$0.contains(where: \.isNumber) }
            .joined(separator: " ")
    }

    static func noteId(_ rule: RecurrenceRuleSnapshot) -> String {
        SHA256.hash(data: Data("\(rule.id.uuidString)|\(rule.note)".utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

// MARK: - Text

extension AISummary {
    enum SectionID: String { case request, summary, trend, categories, planned, goals }

    func sections(choices: AISummaryNameChoices, masked: Bool) -> [(id: SectionID, text: String)] {
        let all: [(id: SectionID, text: String)] = [
            (.request, requestText(choices)),
            (.summary, summaryText),
            (.trend, trendText(masked: masked)),
            (.categories, categoriesText(choices, masked: masked)),
            (.planned, plannedText(choices, masked: masked)),
            (.goals, goalsText(choices, masked: masked)),
        ]
        return all.filter { !$0.text.isEmpty }
    }

    /// What leaves the app: the unmasked sections joined by a blank line.
    func text(choices: AISummaryNameChoices) -> String {
        sections(choices: choices, masked: false).map(\.text).joined(separator: "\n\n")
    }

    /// Rounded to the nearest 10; a small non-zero amount never reads as zero.
    static func amountText(_ value: Decimal, currency: String, masked: Bool = false) -> String {
        guard !masked else { return "••••" }
        func money(_ amount: Decimal) -> String {
            amount.formatted(.currency(code: currency).precision(.fractionLength(0)))
        }
        // Cents decide what is zero: a conversion can leave a residue far below them.
        if value.roundedToCents == 0 { return money(0) }
        if abs(value) < 10 {
            let small = String(localized: "aiSummary.lessThan", defaultValue: "less than \(money(10))")
            return value > 0 ? small
                : String(localized: "aiSummary.slightlyNegative", defaultValue: "slightly negative (\(small))")
        }
        var input = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, -1, .plain)
        return money(rounded)
    }

    private func amount(_ value: Decimal, _ masked: Bool) -> String {
        Self.amountText(value, currency: baseCurrency, masked: masked)
    }

    private func placeholder(_ name: CustomName) -> String {
        switch name.kind {
        case .category: String(localized: "aiSummary.placeholder.category", defaultValue: "Category \(name.number)")
        case .goal: String(localized: "aiSummary.placeholder.goal", defaultValue: "Goal \(name.number)")
        }
    }

    private func shown(_ name: Name, _ choices: AISummaryNameChoices) -> String {
        guard let id = name.customId, choices.hidden.contains(id),
              let custom = customNames.first(where: { $0.id == id }) else { return name.display }
        return placeholder(custom)
    }

    /// Replaces every hidden name written inside a shareable note, longest first, in one pass.
    /// The names lose the same words the note lost ("&", numbers), or they would not be found.
    private func redacted(_ note: String, _ choices: AISummaryNameChoices) -> String {
        let hidden = customNames
            .filter { choices.hidden.contains($0.id) }
            .map { (name: Self.shareable($0.name), placeholder: placeholder($0)) }
            .filter { !$0.name.isEmpty }
            .sorted { $0.name.count > $1.name.count }
        var result = ""
        var index = note.startIndex
        scan: while index < note.endIndex {
            for item in hidden {
                if let range = note.range(of: item.name, options: [.anchored, .caseInsensitive, .diacriticInsensitive],
                                          range: index..<note.endIndex), !range.isEmpty {
                    result += item.placeholder
                    index = range.upperBound
                    continue scan
                }
            }
            result.append(note[index])
            index = note.index(after: index)
        }
        return result
    }

    private func section(_ title: String, _ bullets: [String]) -> String {
        bullets.isEmpty ? "" : "\(title)\n\n" + bullets.map { "- \($0)" }.joined(separator: "\n")
    }

    private func requestText(_ choices: AISummaryNameChoices) -> String {
        var lines = [
            String(localized: "aiSummary.request.analyse",
                   defaultValue: "Please analyse my finances using the summary below. How am I doing, and what can I improve?"),
            String(localized: "aiSummary.request.priorities",
                   defaultValue: "Tell me the three most important things to work on, with amounts."),
            String(localized: "aiSummary.request.budgets",
                   defaultValue: "Start from my budgets and suggest realistic changes."),
            String(localized: "aiSummary.request.missing",
                   defaultValue: "If something you need is missing, say so instead of guessing."),
        ]
        if customNames.contains(where: { choices.hidden.contains($0.id) }) {
            lines.append(String(localized: "aiSummary.request.hidden",
                                defaultValue: "Names like 'Category 1' are hidden on purpose: don't ask what they stand for."))
        }
        return lines.joined(separator: "\n")
    }

    private var summaryText: String {
        var bullets = [
            String(localized: "aiSummary.summary.currency", defaultValue: "Currency: \(baseCurrency)"),
            String(localized: "aiSummary.summary.rounding", defaultValue: "Amounts are rounded to the nearest 10."),
        ]
        if cycles.count == 1 {
            bullets.append(String(localized: "aiSummary.summary.oneCycle",
                                  defaultValue: "1 complete pay cycle: \(cycles[0].name)."))
        } else {
            bullets.append(String(
                localized: "aiSummary.summary.cycles",
                defaultValue: "\(cycles.count) complete pay cycles, from \(cycles.first?.name ?? "") to \(cycles.last?.name ?? "")."
            ))
        }
        bullets += [
            String(localized: "aiSummary.summary.current", defaultValue: "The current pay cycle is not included."),
            String(localized: "aiSummary.summary.balance", defaultValue: "My account balance is not included."),
            String(localized: "aiSummary.summary.goalTransfers",
                   defaultValue: "Money moved into goals is not counted as spending."),
        ]
        if cycles.contains(where: \.showsSplit) {
            bullets.append(String(
                localized: "aiSummary.summary.regularIncome",
                defaultValue: "Regular income means payments from a recurring rule, or similar amounts received in most cycles; anything else is other income."
            ))
        }
        if !convertedCurrencies.isEmpty {
            let codes = convertedCurrencies.joined(separator: ", ")
            bullets.append(String(localized: "aiSummary.summary.converted",
                                  defaultValue: "Includes amounts converted from \(codes) at indicative rates."))
        }
        return section("# " + String(localized: "aiSummary.summary.title", defaultValue: "Financial summary"), bullets)
    }

    private func trendText(masked: Bool) -> String {
        let bullets = cycles.map { cycle -> String in
            let spent = amount(cycle.spent, masked)
            let saved = amount(cycle.saved, masked)
            guard cycle.showsSplit else {
                let income = amount(cycle.income, masked)
                return String(localized: "aiSummary.trend.cycle",
                              defaultValue: "\(cycle.name): income \(income), spent \(spent), saved \(saved)")
            }
            let regular = amount(cycle.income - cycle.otherIncome, masked)
            let other = amount(cycle.otherIncome, masked)
            return String(
                localized: "aiSummary.trend.cycleSplit",
                defaultValue: "\(cycle.name): regular income \(regular), other income \(other), spent \(spent), saved \(saved)"
            )
        }
        return section("## " + String(localized: "aiSummary.trend.title", defaultValue: "Trend"), bullets)
    }

    private func averageAndLast(_ average: Decimal, _ last: Decimal, _ masked: Bool) -> [String] {
        [
            String(localized: "aiSummary.categories.average", defaultValue: "average \(amount(average, masked))"),
            String(localized: "aiSummary.categories.last", defaultValue: "last cycle \(amount(last, masked))"),
        ]
    }

    private func word(_ trend: Trend) -> String {
        switch trend {
        case .rising: String(localized: "aiSummary.categories.rising", defaultValue: "rising")
        case .falling: String(localized: "aiSummary.categories.falling", defaultValue: "falling")
        case .stable: String(localized: "aiSummary.categories.stable", defaultValue: "stable")
        }
    }

    private func categoriesText(_ choices: AISummaryNameChoices, masked: Bool) -> String {
        var bullets = categories.map { line -> String in
            var parts = averageAndLast(line.average, line.last, masked)
            if let trend = line.trend { parts.append(word(trend)) }
            if let budget = line.budget {
                parts.append(String(localized: "aiSummary.categories.budget", defaultValue: "budget \(amount(budget, masked))"))
            }
            return "\(shown(line.name, choices)): " + parts.joined(separator: " · ")
        }
        if let other = otherExpenses {
            var parts = averageAndLast(other.average, other.last, masked)
            if let budget = other.budgetTotal {
                parts.append(String(localized: "aiSummary.categories.groupedBudgets",
                                    defaultValue: "budgets for these categories: \(amount(budget, masked))"))
            }
            let label = String(localized: "aiSummary.categories.other", defaultValue: "Other expenses")
            bullets.append("\(label): " + parts.joined(separator: " · "))
        }
        let title = String(localized: "aiSummary.categories.title", defaultValue: "Spending by category (per cycle)")
        return section("## " + title, bullets)
    }

    private func monthAndYear(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }

    private func plannedText(_ choices: AISummaryNameChoices, masked: Bool) -> String {
        let bullets = planned.map { line -> String in
            var label: String
            var value = amount(abs(line.amount), masked)
            if line.isGoal {
                label = line.name.display.isEmpty
                    ? String(localized: "aiSummary.planned.transferUnknown", defaultValue: "Transfer to a goal")
                    : String(localized: "aiSummary.planned.transfer", defaultValue: "Transfer to \(shown(line.name, choices))")
            } else {
                label = shown(line.name, choices)
                if let id = line.noteId, choices.shownNotes.contains(id),
                   let note = recurringNotes.first(where: { $0.id == id }) {
                    label += " (\(redacted(note.note, choices)))"
                }
                value = line.amount < 0
                    ? String(localized: "aiSummary.planned.expense", defaultValue: "expense \(value)")
                    : String(localized: "aiSummary.planned.income", defaultValue: "income \(value)")
            }
            var parts = [
                label,
                line.cadence,
                value,
                String(localized: "aiSummary.planned.next", defaultValue: "next due \(monthAndYear(line.nextDue))"),
            ]
            if !line.inAverages {
                parts.append(String(localized: "aiSummary.planned.notInAverages", defaultValue: "not included in the averages"))
            }
            return parts.joined(separator: " · ")
        }
        let title = String(localized: "aiSummary.planned.title", defaultValue: "Planned income and expenses")
        return section("## " + title, bullets)
    }

    private func goalsText(_ choices: AISummaryNameChoices, masked: Bool) -> String {
        let bullets = goals.map { goal -> String in
            var parts = [String(localized: "aiSummary.goals.saved",
                                defaultValue: "saved \(amount(goal.saved, masked)) of \(amount(goal.target, masked))")]
            if let deadline = goal.deadline {
                parts.append(String(localized: "aiSummary.goals.deadline", defaultValue: "deadline \(monthAndYear(deadline))"))
            }
            return "\(shown(goal.name, choices)): " + parts.joined(separator: " · ")
        }
        return section("## " + String(localized: "aiSummary.goals.title", defaultValue: "Goals"), bullets)
    }
}
