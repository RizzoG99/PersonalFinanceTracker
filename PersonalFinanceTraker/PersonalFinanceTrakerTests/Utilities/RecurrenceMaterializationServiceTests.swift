import Testing
import Foundation
import SwiftData
@testable import PersonalFinanceTraker

struct RecurrenceMaterializationServiceTests {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func materializesDueOccurrencesAndAdvancesCursor() async throws {
        let mock = MockTransactionRepository()
        mock.stubbedRecurrenceRules = [
            .test(startDate: date(2026, 1, 1), amount: -1200, category: "Rent")
        ]
        let service = RecurrenceMaterializationService()

        let didMaterialize = try await service.materialize(using: mock, today: date(2026, 3, 1))

        #expect(didMaterialize)
        #expect(mock.materializeOccurrencesCalls.count == 1)
        let call = mock.materializeOccurrencesCalls[0]
        #expect(call.inputs.map(\.timestamp) == [date(2026, 1, 1), date(2026, 2, 1), date(2026, 3, 1)])
        #expect(call.inputs.allSatisfy { $0.recurrenceRuleId == call.ruleId })
        #expect(call.newCursor == date(2026, 3, 1))
    }

    // #488: a payment is due from the start of its day. A rule saved at 18:00 is recorded the
    // first time the app opens on the due date, even at 09:00, and the row carries the start
    // of that day. The cursor keeps the saved hour, so a later pass the same day adds nothing.
    @Test func recordsTodaysOccurrenceBeforeItsSavedHourAtStartOfDay() async throws {
        let calendar = Calendar.current
        let saved = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 18))!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 9))!
        let mock = MockTransactionRepository()
        mock.stubbedRecurrenceRules = [.test(startDate: saved, amount: -1200, category: "Rent")]
        let service = RecurrenceMaterializationService()

        let didMaterialize = try await service.materialize(using: mock, today: morning)

        #expect(didMaterialize)
        let call = try #require(mock.materializeOccurrencesCalls.first)
        #expect(call.inputs.map(\.timestamp) == [date(2026, 1, 1), date(2026, 2, 1), date(2026, 3, 1)])
        #expect(call.newCursor == calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 18)))
    }

    @Test func skipsRuleWithNoDueOccurrencesYet() async throws {
        let mock = MockTransactionRepository()
        mock.stubbedRecurrenceRules = [
            .test(startDate: date(2026, 5, 1), amount: -1200, category: "Rent")
        ]
        let service = RecurrenceMaterializationService()

        let didMaterialize = try await service.materialize(using: mock, today: date(2026, 3, 1))

        #expect(!didMaterialize)
        #expect(mock.materializeOccurrencesCalls.isEmpty)
    }

    // #471: a goal's saved amount is the sum of the rows carrying its goalId. End to end against
    // the real store, so the goalId has to survive the insert and the cursor the second pass.
    @Test func goalTransferRulesRecordEachGoalsOwnRowsExactlyOnce() async throws {
        let schema = Schema([TransactionModel.self, CategoryModel.self, RecurrenceRule.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let actor = TransactionActor(modelContainer: try ModelContainer(for: schema, configurations: [config]))
        let holiday = UUID(), car = UUID()
        for (goal, amount) in [(holiday, Decimal(-200)), (car, Decimal(-50))] {
            try await actor.addRecurrenceRule(RecurrenceRuleInput(
                frequency: .monthly, interval: 1, startDate: date(2026, 1, 1),
                amount: amount, note: "", category: "→ Goal", currencyCode: "EUR", goalId: goal
            ))
        }
        let service = RecurrenceMaterializationService()

        let first = try await service.materialize(using: actor, today: date(2026, 3, 1))
        let second = try await service.materialize(using: actor, today: date(2026, 3, 1))

        #expect(first)
        #expect(!second)
        let rows = try await actor.fetchAll()
        #expect(rows.count == 6)
        #expect(rows.filter { $0.goalId == holiday }.map(\.amount) == [-200, -200, -200])
        #expect(rows.filter { $0.goalId == car }.map(\.amount) == [-50, -50, -50])
    }

    @Test func concurrentCallsOnlyFetchRulesOnce() async throws {
        let mock = MockTransactionRepository()
        mock.fetchActiveRecurrenceRulesDelayNanoseconds = 50_000_000 // 50ms — forces overlap
        mock.stubbedRecurrenceRules = [
            .test(startDate: date(2026, 1, 1), amount: -1200, category: "Rent")
        ]
        let service = RecurrenceMaterializationService()

        async let first = service.materialize(using: mock, today: date(2026, 3, 1))
        async let second = service.materialize(using: mock, today: date(2026, 3, 1))
        let results = try await (first, second)

        #expect(mock.fetchActiveRecurrenceRulesCallCount == 1)
        #expect(results.0 && results.1)
        #expect(mock.fetchActiveRecurrenceRulesCallCount == 1)
    }
}
