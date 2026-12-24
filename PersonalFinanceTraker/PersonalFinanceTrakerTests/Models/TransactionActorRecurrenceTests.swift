import Testing
import Foundation
import SwiftData
@testable import PersonalFinanceTraker

struct TransactionActorRecurrenceTests {
    private func makeActor() -> TransactionActor {
        let schema = Schema([TransactionModel.self, CategoryModel.self, RecurrenceRule.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try! ModelContainer(for: schema, configurations: [config])
        return TransactionActor(modelContainer: container)
    }

    /// Same schema, backed by a real SQLite file instead of memory — the in-memory store above
    /// evaluates #Predicate by walking Swift values, which is not how the on-device store
    /// resolves Decimal/optional-UUID comparisons. A predicate bug that only shows up against
    /// SQLite would pass every test above and still fail for a real user (#152).
    private func makeFileBackedActor() -> TransactionActor {
        let schema = Schema([TransactionModel.self, CategoryModel.self, RecurrenceRule.self])
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TransactionActorRecurrenceTests-\(UUID().uuidString).sqlite")
        let config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try! ModelContainer(for: schema, configurations: [config])
        return TransactionActor(modelContainer: container)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func ruleInput(startDate: Date) -> RecurrenceRuleInput {
        RecurrenceRuleInput(frequency: .monthly, interval: 1, startDate: startDate, amount: -1200, note: "Rent", category: "Housing", currencyCode: "EUR")
    }

    @Test func addAndFetchActiveRecurrenceRule() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)

        let active = try await actor.fetchActiveRecurrenceRules()
        #expect(active.count == 1)
        #expect(active[0].id == input.id)
        #expect(active[0].frequency == .monthly)
    }

    @Test func forecastOnlyFlagRoundTrips() async throws {
        let actor = makeActor()
        let input = RecurrenceRuleInput(frequency: .monthly, interval: 1, startDate: date(2026, 1, 1), autoRecord: false, amount: -40, note: "Gym", category: "Fitness", currencyCode: "EUR")
        try await actor.addRecurrenceRule(input)
        #expect(try await actor.fetchRecurrenceRule(id: input.id)?.autoRecord == false)
        try await actor.addRecurrenceRule(ruleInput(startDate: date(2026, 1, 1)))
        #expect(try await actor.fetchAllRecurrenceRules().filter(\.autoRecord).count == 1)
    }

    @Test func fetchActiveExcludesRulesClosedInThePast() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)
        try await actor.closeRecurrenceRule(id: input.id, endDate: date(2026, 1, 15))

        // fetchActiveRecurrenceRules compares against "now", so a rule closed in 2026-01
        // stays excluded as long as the test runs after that date.
        let active = try await actor.fetchActiveRecurrenceRules()
        #expect(active.isEmpty)
    }

    /// #366: with no sort, the list could change order from one launch to the next.
    @Test func rulesComeSoonestFirstThenByNameWithEndedLast() async throws {
        let actor = makeFileBackedActor()
        let soon = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 3, to: .now)!)
        let later = Calendar.current.date(byAdding: .day, value: 10, to: .now)!
        func rule(_ note: String, _ startDate: Date) -> RecurrenceRuleInput {
            RecurrenceRuleInput(frequency: .monthly, interval: 1, startDate: startDate, amount: -10, note: note, category: "Housing", currencyCode: "EUR")
        }

        // Saved in the reverse of the expected order, so the store's row order fails this. The
        // rows show the day only, so Rule A's later hour must not put it after Rule B.
        let ended = rule("Aaa ended", date(2026, 1, 1))
        try await actor.addRecurrenceRule(ended)
        try await actor.closeRecurrenceRule(id: ended.id, endDate: date(2026, 1, 15))
        for input in [rule("Later", later), rule("Rule B", soon.addingTimeInterval(9 * 3600)), rule("Rule A", soon.addingTimeInterval(10 * 3600))] {
            try await actor.addRecurrenceRule(input)
        }

        #expect(try await actor.fetchAllRecurrenceRules().map(\.note) == ["Rule A", "Rule B", "Later", "Aaa ended"])
        #expect(try await actor.fetchActiveRecurrenceRules().map(\.note) == ["Rule A", "Rule B", "Later"])
    }

    @Test func fetchRecurrenceRuleById() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)

        let fetched = try await actor.fetchRecurrenceRule(id: input.id)
        #expect(fetched?.id == input.id)
        #expect(try await actor.fetchRecurrenceRule(id: UUID()) == nil)
    }

    @Test func materializeOccurrencesInsertsTaggedTransactionsAndAdvancesCursor() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)

        let txInputs = [
            TransactionInput(timestamp: date(2026, 1, 1), amount: -1200, note: "Rent", category: "Housing", currencyCode: "EUR", recurrenceRuleId: input.id),
            TransactionInput(timestamp: date(2026, 2, 1), amount: -1200, note: "Rent", category: "Housing", currencyCode: "EUR", recurrenceRuleId: input.id)
        ]
        try await actor.materializeOccurrences(ruleId: input.id, inputs: txInputs, newCursor: date(2026, 2, 1))

        let all = try await actor.fetchAll()
        #expect(all.count == 2)
        #expect(all.allSatisfy { $0.recurrenceRuleId == input.id })

        let rule = try await actor.fetchRecurrenceRule(id: input.id)
        #expect(rule?.lastMaterializedDate == date(2026, 2, 1))
    }

    @Test func updateRecurrenceRuleMutatesTemplateInPlace() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)

        let updated = RecurrenceRuleInput(id: input.id, frequency: .monthly, interval: 1, startDate: input.startDate, amount: -1500, note: "Rent (increased)", category: "Housing", currencyCode: "EUR")
        try await actor.updateRecurrenceRule(id: input.id, with: updated)

        let rule = try await actor.fetchRecurrenceRule(id: input.id)
        #expect(rule?.amount == -1500)
        #expect(rule?.note == "Rent (increased)")
        #expect(rule?.startDate == input.startDate) // unchanged — v1 edit UI never changes cadence
    }

    // #471: the auto-record switch on an existing rule, both ways.
    @Test func updateRecurrenceRulePersistsAutoRecord() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)

        for autoRecord in [false, true] {
            let updated = RecurrenceRuleInput(id: input.id, frequency: .monthly, interval: 1, startDate: input.startDate, autoRecord: autoRecord, amount: -1200, note: "Rent", category: "Housing", currencyCode: "EUR")
            try await actor.updateRecurrenceRule(id: input.id, with: updated)
            #expect(try await actor.fetchRecurrenceRule(id: input.id)?.autoRecord == autoRecord)
        }
    }

    @Test func deleteOccurrencesRemovesRowsAndResetsCursor() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)
        try await actor.materializeOccurrences(
            ruleId: input.id,
            inputs: [
                TransactionInput(timestamp: date(2026, 1, 1), amount: -1200, note: "Rent", category: "Housing", currencyCode: "EUR", recurrenceRuleId: input.id),
                TransactionInput(timestamp: date(2026, 2, 1), amount: -1200, note: "Rent", category: "Housing", currencyCode: "EUR", recurrenceRuleId: input.id)
            ],
            newCursor: date(2026, 2, 1)
        )

        try await actor.deleteOccurrences(recurrenceRuleId: input.id, from: date(2026, 2, 1))

        let all = try await actor.fetchAll()
        #expect(all.count == 1) // January row survives, February row (>= cutoff) is removed
        #expect(all[0].timestamp == date(2026, 1, 1))

        let rule = try await actor.fetchRecurrenceRule(id: input.id)
        #expect(rule!.lastMaterializedDate! < date(2026, 2, 1))
    }

    @Test func addRecurrenceRulePreservesEndDateAndMaterializationCursor() async throws {
        let actor = makeActor()
        let input = RecurrenceRuleInput(
            frequency: .monthly,
            interval: 1,
            startDate: date(2026, 1, 1),
            endDate: date(2026, 6, 1),
            lastMaterializedDate: date(2026, 3, 1),
            amount: -1200,
            note: "Rent",
            category: "Housing",
            currencyCode: "EUR"
        )
        try await actor.addRecurrenceRule(input)

        let fetched = try await actor.fetchRecurrenceRule(id: input.id)
        #expect(fetched?.endDate == date(2026, 6, 1))
        #expect(fetched?.lastMaterializedDate == date(2026, 3, 1))
    }

    @Test func deleteAllTransactionsRemovesEverything() async throws {
        let actor = makeActor()
        try await actor.addBatch([
            TransactionInput(timestamp: date(2026, 1, 1), amount: -10, note: "A", category: "Food", currencyCode: "EUR"),
            TransactionInput(timestamp: date(2026, 1, 2), amount: -20, note: "B", category: "Food", currencyCode: "EUR")
        ])
        #expect(try await actor.fetchAll().count == 2)

        try await actor.deleteAllTransactions()

        #expect(try await actor.fetchAll().isEmpty)
    }

    @Test func deleteAllRecurrenceRulesRemovesEverything() async throws {
        let actor = makeActor()
        try await actor.addRecurrenceRule(ruleInput(startDate: date(2026, 1, 1)))
        try await actor.addRecurrenceRule(ruleInput(startDate: date(2026, 2, 1)))
        #expect(try await actor.fetchActiveRecurrenceRules().count == 2)

        try await actor.deleteAllRecurrenceRules()

        #expect(try await actor.fetchActiveRecurrenceRules().isEmpty)
    }

    @Test func advanceRecurrenceRuleMovesCursorAndAmount() async throws {
        let actor = makeActor()
        let input = ruleInput(startDate: date(2026, 1, 1))
        try await actor.addRecurrenceRule(input)

        try await actor.advanceRecurrenceRule(id: input.id, cursor: date(2026, 3, 1), amount: -1234)
        let moved = try #require(try await actor.fetchRecurrenceRule(id: input.id))
        #expect(moved.lastMaterializedDate == date(2026, 3, 1))
        #expect(moved.amount == -1234)

        try await actor.advanceRecurrenceRule(id: input.id, cursor: date(2026, 4, 1), amount: nil)
        let kept = try #require(try await actor.fetchRecurrenceRule(id: input.id))
        #expect(kept.lastMaterializedDate == date(2026, 4, 1))
        #expect(kept.amount == -1234)
    }

}
