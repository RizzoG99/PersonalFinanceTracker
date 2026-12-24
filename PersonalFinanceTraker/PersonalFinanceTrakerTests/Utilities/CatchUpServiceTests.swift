//
//  CatchUpServiceTests.swift
//  PersonalFinanceTrakerTests
//

import Foundation
import Testing
@testable import PersonalFinanceTraker

struct CatchUpServiceTests {
    private let calendar = Calendar(identifier: .gregorian)

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 8, day: 15, hour: 12))!
    }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: now)!
    }

    private func logged(_ offsets: [Int]) -> [TransactionSnapshot] {
        offsets.map { TransactionSnapshot.test(timestamp: day($0), amount: -5, category: "Food") }
    }

    private func missed(_ transactions: [TransactionSnapshot], noSpend: Set<String> = []) -> [Date] {
        CatchUpService.missedDays(
            transactions: transactions, noSpendDateKeys: noSpend, now: now, calendar: calendar
        )
    }

    // S6: 2 of the last 7 days have nothing, so exactly those 2 show, newest first.
    @Test func listsExactlyTheDaysWithNothingLogged() {
        let result = missed(logged([-1, -3, -4, -5, -7]))
        #expect(result == [day(-2), day(-6)].map { calendar.startOfDay(for: $0) })
    }

    // S7: a no-spend check-in takes the day off the list.
    @Test func aNoSpendDayLeavesTheList() {
        let key = DailyCheckInService.dateKey(for: day(-2), calendar: calendar)
        let result = missed(logged([-1, -3, -4, -5, -7]), noSpend: [key])
        #expect(result == [calendar.startOfDay(for: day(-6))])
    }

    @Test func todayIsNeverListed() {
        #expect(missed(logged([-1])).isEmpty)
        #expect(missed(logged([0, -1])).isEmpty)
    }

    // First run: nothing before the first logged day counts as missed.
    @Test func nothingBeforeTheFirstLoggedDay() {
        #expect(missed([]).isEmpty)
        #expect(missed(logged([-3])) == [day(-2), day(-1)].reversed().map { calendar.startOfDay(for: $0) })
    }

    @Test func neverListsMoreThanSevenDays() {
        #expect(missed(logged([-30])).count == CatchUpService.windowDays)
    }

    // The streak counts a no-spend day like a logged one, so catching up extends it.
    @Test func aCaughtUpDayExtendsTheStreak() {
        let transactions = logged([0, -2])
        let key = DailyCheckInService.dateKey(for: day(-1), calendar: calendar)
        let before = DailyCheckInService.computeStatus(
            transactions: transactions, noSpendDateKeys: [], now: now, calendar: calendar
        )
        let after = DailyCheckInService.computeStatus(
            transactions: transactions, noSpendDateKeys: [key], now: now, calendar: calendar
        )
        #expect(before.currentStreakDays == 1)
        #expect(after.currentStreakDays == 3)
    }

    @Test func theAddDraftIsDatedToTheMissedDayAtNoon() {
        let draft = CatchUpService.draft(for: calendar.startOfDay(for: day(-2)), calendar: calendar)
        #expect(calendar.isDate(draft.date, inSameDayAs: day(-2)))
        #expect(calendar.component(.hour, from: draft.date) == 12)
        #expect(draft.amount == 0)
    }
}
