//
//  HabitLoggingServiceTests.swift
//  PersonalFinanceTrakerTests
//

import Foundation
import Testing
@testable import PersonalFinanceTraker

struct HabitLoggingServiceTests {
    private let calendar = Calendar(identifier: .gregorian)

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 8, day: 15, hour: 12))!
    }

    private func day(_ offset: Int, hour: Int = 12) -> Date {
        let date = calendar.date(byAdding: .day, value: offset, to: now)!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date)!
    }

    @Test func statusForNoTransactions() {
        let status = HabitLoggingService.computeStatus(transactions: [], now: now, calendar: calendar)
        #expect(!status.hasLoggedToday)
        #expect(status.todayCount == 0)
        #expect(status.currentStreakDays == 0)
    }

    @Test func statusCountsLoggedToday() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(0, hour: 9), amount: -5, category: "Food"),
        ]
        let status = HabitLoggingService.computeStatus(transactions: transactions, now: now, calendar: calendar)
        #expect(status.hasLoggedToday)
        #expect(status.todayCount == 1)
        #expect(status.currentStreakDays == 1)
    }

    @Test func statusCountsMultipleTransactionsToday() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(0, hour: 9), amount: -5, category: "Food"),
            TransactionSnapshot.test(timestamp: day(0, hour: 10), amount: -6, category: "Food"),
        ]
        let status = HabitLoggingService.computeStatus(transactions: transactions, now: now, calendar: calendar)
        #expect(status.todayCount == 2)
        #expect(status.currentStreakDays == 1)
    }

    @Test func statusCountsConsecutiveStreak() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(0), amount: -5, category: "Food"),
            TransactionSnapshot.test(timestamp: day(-1), amount: -6, category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: 100, category: "Salary"),
        ]
        let status = HabitLoggingService.computeStatus(transactions: transactions, now: now, calendar: calendar)
        #expect(status.currentStreakDays == 3)
    }

    @Test func statusStopsAtBrokenStreak() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(0), amount: -5, category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -6, category: "Food"),
        ]
        let status = HabitLoggingService.computeStatus(transactions: transactions, now: now, calendar: calendar)
        #expect(status.currentStreakDays == 1)
    }

    @Test func quickTemplatesExcludeTransfers() {
        let goalId = UUID()
        let transactions = [
            TransactionSnapshot.test(timestamp: day(-1), amount: -20, note: "Transfer", category: "Savings", goalId: goalId),
            TransactionSnapshot.test(timestamp: day(-2), amount: -20, note: "Transfer", category: "Savings", goalId: goalId),
            TransactionSnapshot.test(timestamp: day(-3), amount: -20, note: "Transfer", category: "Savings", goalId: goalId),
            TransactionSnapshot.test(timestamp: day(-2), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-4), amount: -8, note: "Coffee", category: "Food"),
        ]
        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)
        #expect(templates.count == 1)
        #expect(templates.first?.note == "Coffee")
    }

    @Test func quickTemplatesDedupeRepeatedTemplates() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(-1), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -12, note: "Lunch", category: "Food"),
        ]
        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)
        #expect(templates.count == 1)
        #expect(templates.first?.frequency == 3)
        #expect(templates.first?.note == "Coffee")
    }

    @Test func quickTemplatesSortByFrequencyThenRecency() {
        let transactions = [
            // "Frequent" wins on count; "Recent" and "Older" tie on count so recency breaks it.
            TransactionSnapshot.test(timestamp: day(-2), amount: -8, note: "Frequent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -8, note: "Frequent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-5), amount: -8, note: "Frequent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-6), amount: -8, note: "Frequent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-1), amount: -4, note: "Recent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -4, note: "Recent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -4, note: "Recent", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-4), amount: -3, note: "Older", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-5), amount: -3, note: "Older", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-7), amount: -3, note: "Older", category: "Food"),
        ]
        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)
        #expect(templates.map(\.note) == ["Frequent", "Recent", "Older"])
    }

    @Test func quickTemplatesPreserveIncomeAndExpenseSigns() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(-1), amount: 100, note: "Pay", category: "Salary"),
            TransactionSnapshot.test(timestamp: day(-4), amount: 100, note: "Pay", category: "Salary"),
            TransactionSnapshot.test(timestamp: day(-5), amount: 100, note: "Pay", category: "Salary"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-6), amount: -8, note: "Coffee", category: "Food"),
        ]
        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)
        #expect(templates.contains { $0.note == "Pay" && !$0.isExpense && $0.amount == 100 })
        #expect(templates.contains { $0.note == "Coffee" && $0.isExpense && $0.amount == -8 })
    }

    @Test func quickTemplatesRequireThreeDistinctLoggedDays() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(-1, hour: 9), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-1, hour: 12), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -12, note: "Lunch", category: "Food"),
        ]

        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)

        #expect(templates.isEmpty)
    }

    @Test func quickTemplatesExcludeRecurringOccurrences() {
        let ruleId = UUID()
        let transactions = [
            // A subscription repeats at a byte-identical amount, so it used to outrank every
            // hand-logged habit — and tapping it would duplicate what the rule already writes.
            TransactionSnapshot.test(timestamp: day(-1), amount: -9.99, note: "iCloud", category: "Bills", recurrenceRuleId: ruleId),
            TransactionSnapshot.test(timestamp: day(-2), amount: -9.99, note: "iCloud", category: "Bills", recurrenceRuleId: ruleId),
            TransactionSnapshot.test(timestamp: day(-3), amount: -9.99, note: "iCloud", category: "Bills", recurrenceRuleId: ruleId),
            TransactionSnapshot.test(timestamp: day(-4), amount: -9.99, note: "iCloud", category: "Bills", recurrenceRuleId: ruleId),
            TransactionSnapshot.test(timestamp: day(-2), amount: -1.20, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-3), amount: -1.20, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-5), amount: -1.20, note: "Coffee", category: "Food"),
        ]

        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)

        #expect(templates.map(\.note) == ["Coffee"])
    }

    @Test func quickTemplatesExcludeStaleHabits() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(-20), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-25), amount: -8, note: "Coffee", category: "Food"),
            TransactionSnapshot.test(timestamp: day(-30), amount: -8, note: "Coffee", category: "Food"),
        ]

        let templates = HabitLoggingService.quickTemplates(from: transactions, now: now, calendar: calendar)

        #expect(templates.isEmpty)
    }

    @Test func quickTemplateDisplayLabelPrefersNoteOverCategory() {
        let withNote = QuickTransactionTemplate(
            amount: -8,
            note: "Coffee",
            category: "Food",
            currencyCode: "EUR",
            lastUsed: now,
            frequency: 1
        )
        let withoutNote = QuickTransactionTemplate(
            amount: -5,
            note: " ",
            category: "Banking Fees",
            currencyCode: "EUR",
            lastUsed: now,
            frequency: 1
        )

        #expect(withNote.displayLabel == "Coffee")
        #expect(withoutNote.displayLabel == "Banking Fees")
    }

    @Test func quickTemplateSignedDisplayAmountFormatsIncomeAndExpense() {
        let expense = QuickTransactionTemplate(
            amount: -8,
            note: "Coffee",
            category: "Food",
            currencyCode: "EUR",
            lastUsed: now,
            frequency: 1
        )
        let income = QuickTransactionTemplate(
            amount: 100,
            note: "Pay",
            category: "Salary",
            currencyCode: "EUR",
            lastUsed: now,
            frequency: 1
        )

        #expect(expense.signedDisplayAmount == Decimal(-8).formatted(.currency(code: "EUR").sign(strategy: .always())))
        #expect(income.signedDisplayAmount == Decimal(100).formatted(.currency(code: "EUR").sign(strategy: .always())))
    }

    @Test func reminderPromptRequiresEnoughHistoryAndOptInGap() {
        let transactions = [
            TransactionSnapshot.test(timestamp: day(0), amount: -5, category: "Food"),
            TransactionSnapshot.test(timestamp: day(-1), amount: -6, category: "Food"),
            TransactionSnapshot.test(timestamp: day(-2), amount: -7, category: "Food"),
        ]

        #expect(HabitLoggingService.shouldShowReminderPrompt(
            transactions: transactions,
            remindersEnabled: false,
            promptDismissed: false,
            calendar: calendar
        ))
        #expect(!HabitLoggingService.shouldShowReminderPrompt(
            transactions: transactions,
            remindersEnabled: true,
            promptDismissed: false,
            calendar: calendar
        ))
        #expect(!HabitLoggingService.shouldShowReminderPrompt(
            transactions: transactions,
            remindersEnabled: false,
            promptDismissed: true,
            calendar: calendar
        ))
    }

    // S1/S2 (#494): the banner needs the reminder on in the app, denied in iOS, and not dismissed.
    @Test func permissionBannerShowsOnlyForAnEnabledReminderDeniedByIOS() {
        func show(_ enabled: Bool, _ permission: ReminderPermissionState, _ dismissed: Bool) -> Bool {
            HabitLoggingService.shouldShowPermissionBanner(
                remindersEnabled: enabled, permission: permission, dismissed: dismissed
            )
        }
        #expect(show(true, .denied, false))
        #expect(!show(true, .denied, true))
        #expect(!show(false, .denied, false))
        #expect(!show(true, .allowed, false))
        #expect(!show(true, .notDetermined, false))
    }
}
