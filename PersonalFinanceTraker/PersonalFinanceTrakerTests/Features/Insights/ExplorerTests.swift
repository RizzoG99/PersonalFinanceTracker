import Testing
import Foundation
import SwiftUI
@testable import PersonalFinanceTraker

private let utc: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    cal.firstWeekday = 2 // Monday
    return cal
}()

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    utc.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}

struct ExplorerPeriodTests {

    @Test func monthIsTheCalendarMonthEndExclusive() {
        let p = ExplorerPeriod.current(.month, now: date(2026, 9, 15), calendar: utc)
        #expect(p.interval.start == date(2026, 9, 1, 0))
        #expect(p.interval.end == date(2026, 10, 1, 0))
    }

    @Test func previousAndNextCrossTheYearBoundary() {
        let jan = ExplorerPeriod.current(.month, now: date(2026, 1, 10), calendar: utc)
        #expect(jan.previous(calendar: utc).interval.start == date(2025, 12, 1, 0))
        let dec = ExplorerPeriod.current(.month, now: date(2025, 12, 10), calendar: utc)
        #expect(dec.next(calendar: utc).interval.start == date(2026, 1, 1, 0))
        let week = ExplorerPeriod.current(.week, now: date(2026, 1, 1), calendar: utc) // Thursday
        #expect(week.interval.start == date(2025, 12, 29, 0)) // Monday
        #expect(week.previous(calendar: utc).interval.start == date(2025, 12, 22, 0))
    }

    @Test func nextIsDisabledOnlyForTheCurrentPeriod() {
        let now = date(2026, 9, 15)
        let current = ExplorerPeriod.current(.month, now: now, calendar: utc)
        #expect(current.isCurrent(now: now))
        #expect(!current.previous(calendar: utc).isCurrent(now: now))
    }

    @Test func customRangeIsWholeDaysAndStepsByItsOwnLength() {
        let p = ExplorerPeriod.custom(from: date(2026, 8, 3, 15), through: date(2026, 8, 12, 9), calendar: utc)
        #expect(p.interval.start == date(2026, 8, 3, 0))
        #expect(p.interval.end == date(2026, 8, 13, 0)) // 10 days, Aug 12 included
        let prev = p.previous(calendar: utc)
        #expect(prev.interval.start == date(2026, 7, 24, 0))
        #expect(prev.interval.end == date(2026, 8, 3, 0))
        #expect(p.comparisonInterval(now: date(2026, 9, 1), calendar: utc) == prev.interval)
    }

    @Test func finishedPeriodComparesWithTheWholePreviousOne() {
        let aug = ExplorerPeriod.current(.month, now: date(2026, 8, 10), calendar: utc)
        let cmp = aug.comparisonInterval(now: date(2026, 9, 15), calendar: utc)
        #expect(cmp == DateInterval(start: date(2026, 7, 1, 0), end: date(2026, 8, 1, 0)))
    }

    @Test func inProgressPeriodComparesTheSameElapsedStretch() {
        let now = date(2026, 9, 10, 0)
        let sep = ExplorerPeriod.current(.month, now: now, calendar: utc)
        let cmp = sep.comparisonInterval(now: now, calendar: utc)
        #expect(cmp == DateInterval(start: date(2026, 8, 1, 0), end: date(2026, 8, 10, 0)))
    }

    /// Mar 31: 30 elapsed days would run past the end of February — clamp to it.
    @Test(arguments: [2026, 2028]) // 2028: Feb 29
    func comparisonIsClampedToThePreviousPeriodsEnd(year: Int) {
        let now = date(year, 3, 31, 18)
        let mar = ExplorerPeriod.current(.month, now: now, calendar: utc)
        let cmp = mar.comparisonInterval(now: now, calendar: utc)
        #expect(cmp.start == date(year, 2, 1, 0))
        #expect(cmp.end == date(year, 3, 1, 0))
    }
}

struct ExplorerBreakdownTests {
    let service = PieChartDataService()
    let sep = ExplorerPeriod.current(.month, now: date(2026, 9, 15), calendar: utc)
    let now = date(2026, 10, 5) // September is finished

    /// The drill-down list must add up to its row: same filter, same grouping, same currency.
    @Test func everyRowEqualsTheSumOfItsDrillDown() {
        let txs: [TransactionSnapshot] = [
            .test(timestamp: date(2026, 9, 3), amount: -40, category: "🍕 Food"),
            .test(timestamp: date(2026, 9, 1, 0), amount: -10, category: "🍕 Food"),       // first instant: in
            .test(timestamp: date(2026, 10, 1, 0), amount: -999, category: "🍕 Food"),     // next period: out
            .test(timestamp: date(2026, 9, 4), amount: -25, category: ""),                 // → "Other"
            .test(timestamp: date(2026, 9, 5), amount: -30, category: "🍕 Food", currencyCode: "USD"),
            .test(timestamp: date(2026, 9, 6), amount: -500, category: "🎯 Goal", goalId: UUID()), // transfer: out
            .test(timestamp: date(2026, 9, 7), amount: 2000, category: "💼 Salary"),       // income: out
        ]
        let breakdown = ExplorerBreakdown(transactions: txs, categories: [], period: sep, dataType: .expenses, now: now, calendar: utc)

        #expect(Set(breakdown.trends.map(\.category.category)) == ["🍕 Food", "Other"])
        for trend in breakdown.trends {
            let drillDown = service.explorerItems(txs, in: sep.interval, dataType: .expenses)
                .filter { service.groupingKey(for: $0) == trend.category.category }
            #expect(service.categoryTotals(drillDown)[trend.category.category] == trend.category.amount)
        }
        #expect(breakdown.total == breakdown.trends.reduce(0) { $0 + $1.category.amount })
        #expect(breakdown.bars.reduce(Decimal(0)) { $0 + $1.amount } == breakdown.total)
    }

    @Test func deltaComparesWithThePreviousPeriodAndFlagsNewCategories() {
        let txs: [TransactionSnapshot] = [
            .test(timestamp: date(2026, 8, 10), amount: -100, category: "🍕 Food"),
            .test(timestamp: date(2026, 9, 10), amount: -150, category: "🍕 Food"),
            .test(timestamp: date(2026, 9, 11), amount: -20, category: "🎬 Fun"),
        ]
        let trends = ExplorerBreakdown(transactions: txs, categories: [], period: sep, dataType: .expenses, now: now, calendar: utc).trends
        let food = trends.first { $0.category.category == "🍕 Food" }
        let fun = trends.first { $0.category.category == "🎬 Fun" }
        #expect(food?.direction == .up)
        #expect(Int(food?.changePercent ?? 0) == 50)
        #expect(fun?.isNew == true)
        #expect(fun?.changePercent == 0) // "new", not an infinite %
    }

    /// #154: in-progress month, identical pace → flat, and a future-dated recurring charge
    /// doesn't count toward the pace (it still shows in the row amount).
    @Test func inProgressDeltaIsPaceBased() {
        let midSep = date(2026, 9, 15)
        let txs: [TransactionSnapshot] = [
            .test(timestamp: date(2026, 8, 5), amount: -50, category: "🍕 Food"),
            .test(timestamp: date(2026, 8, 25), amount: -50, category: "🍕 Food"), // after Aug 15: not compared
            .test(timestamp: date(2026, 9, 5), amount: -50, category: "🍕 Food"),
            .test(timestamp: date(2026, 9, 28), amount: -500, category: "🍕 Food"), // future-dated
        ]
        let food = ExplorerBreakdown(transactions: txs, categories: [], period: sep, dataType: .expenses, now: midSep, calendar: utc)
            .trends.first
        #expect(food?.category.amount == 550)
        #expect(food?.direction == .flat)
    }

    /// Regression: an income and an expense category named the same used to trap
    /// `Dictionary(uniqueKeysWithValues:)` and crash Insights on launch.
    @Test func sameNamedIncomeAndExpenseCategoriesDoNotCrashAndUseTheMatchingType() {
        let categories: [CategorySnapshot] = [
            .test(name: "Other", type: .income, colorToken: "categoryGreen"),
            .test(name: "Other", type: .expense, colorToken: "categoryRed"),
        ]
        let txs: [TransactionSnapshot] = [.test(timestamp: date(2026, 9, 3), amount: -40, category: "Other")]
        let slice = ExplorerBreakdown(transactions: txs, categories: categories, period: sep, dataType: .expenses, now: now, calendar: utc)
            .trends.first?.category
        #expect(slice?.amount == 40)
        #expect(slice?.color == Color(categoryToken: "categoryRed"))
    }

    @Test func yearHasOneBarPerMonthAndMonthOnePerDay() {
        let year = ExplorerPeriod.current(.year, now: date(2026, 5, 1), calendar: utc)
        #expect(ExplorerBreakdown(transactions: [], categories: [], period: year, dataType: .expenses, now: now, calendar: utc).bars.count == 12)
        #expect(ExplorerBreakdown(transactions: [], categories: [], period: sep, dataType: .expenses, now: now, calendar: utc).bars.count == 30)
    }
}

struct UpcomingChargeTests {
    @Test func everyOccurrenceInTheNext14DaysIncomeIncluded() {
        let now = date(2026, 9, 15, 18)
        let rules: [RecurrenceRuleSnapshot] = [
            .test(frequency: .weekly, startDate: date(2026, 9, 2, 9), amount: -10, category: "Weekly"),  // Sep 16, Sep 23
            // #488: due from the start of today whatever the saved hour, so both are listed until
            // the materialization pass records them (which moves the cursor past them).
            .test(startDate: date(2026, 1, 15, 8), amount: -800, category: "Rent"),
            .test(startDate: date(2026, 1, 15, 22), amount: -9, category: "Gym"),
            .test(startDate: date(2026, 1, 27, 9), amount: 2000, category: "Salary"),
            .test(startDate: date(2026, 1, 16, 9), endDate: date(2026, 6, 1), amount: -5, category: "Ended"),
            .test(startDate: date(2026, 1, 28, 9), amount: -50, category: "→ Trip", goalId: UUID()),
        ]
        let charges = UpcomingCharge.timeline(rules: rules, now: now, calendar: utc)
        #expect(charges.map(\.rule.category) == ["Rent", "Gym", "Weekly", "Weekly", "Salary", "→ Trip"])
        #expect(Set(charges.map(\.id)).count == charges.count)
        let totals = UpcomingCharge.totals(charges)
        #expect(totals.inflow == 2000)
        #expect(totals.outflow == 879)
    }

    /// #488 (and #471): only a planned-only rule due today says the user has to log it.
    @Test func plannedOnlyChargeDueTodayAwaitsManualLog() {
        let now = date(2026, 9, 15, 9)
        let planned = RecurrenceRuleSnapshot.test(startDate: date(2026, 1, 15, 18), autoRecord: false, amount: -240, category: "Loan")
        let auto = RecurrenceRuleSnapshot.test(startDate: date(2026, 1, 15, 18), amount: -9, category: "Gym")
        let charges = UpcomingCharge.timeline(rules: [planned, auto], now: now, calendar: utc)
        #expect(charges.map { $0.awaitsManualLog(now: now, calendar: utc) } == [true, false])
        let tomorrow = UpcomingCharge.timeline(rules: [planned], now: date(2026, 9, 14, 9), calendar: utc)
        #expect(tomorrow.map { $0.awaitsManualLog(now: date(2026, 9, 14, 9), calendar: utc) } == [false])
    }

    /// #488: once today's occurrence is recorded the cursor sits on it, so it is not listed again
    /// (Safe to Spend then counts it as spent, not also as upcoming).
    @Test func recordedOccurrenceTodayIsNotListedAgain() {
        let rule = RecurrenceRuleSnapshot.test(
            startDate: date(2026, 1, 15, 18), lastMaterializedDate: date(2026, 9, 15, 18), amount: -9, category: "Gym"
        )
        #expect(UpcomingCharge.timeline(rules: [rule], now: date(2026, 9, 15, 9), calendar: utc).isEmpty)
    }

    @Test func lastDayIsIncludedTheDayAfterIsNot() {
        let now = date(2026, 9, 1, 8)
        let rules: [RecurrenceRuleSnapshot] = [
            .test(startDate: date(2026, 1, 14, 23), amount: -1, category: "Day13"),
            .test(startDate: date(2026, 1, 15, 0), amount: -1, category: "Day14"),
        ]
        #expect(UpcomingCharge.timeline(rules: rules, now: now, calendar: utc).map(\.rule.category) == ["Day13"])
        #expect(UpcomingCharge.timeline(rules: rules, now: now, days: 7, calendar: utc).isEmpty)
    }

    /// #188: a forecast-only rule whose payment was matched has its cursor moved past that
    /// occurrence — it is paid, not coming.
    @Test func matchedForecastOnlyOccurrenceIsHidden() {
        let rule = RecurrenceRuleSnapshot.test(
            startDate: date(2026, 1, 20, 9), lastMaterializedDate: date(2026, 9, 20, 9),
            autoRecord: false, amount: -240, category: "Loan"
        )
        #expect(UpcomingCharge.timeline(rules: [rule], now: date(2026, 9, 15), calendar: utc).isEmpty)
    }

    /// A forecast-only rule is unpaid until a payment matches it, so today's occurrence stays
    /// listed after its time of day (the last payment's, e.g. midnight for CSV rows) has passed.
    @Test func unpaidForecastOnlyStaysOnTodayAllDay() {
        let now = date(2026, 9, 15, 10)
        let rule = RecurrenceRuleSnapshot.test(startDate: date(2026, 1, 15, 0), autoRecord: false, amount: -240, category: "Loan")
        #expect(UpcomingCharge.timeline(rules: [rule], now: now, calendar: utc).first?.date == date(2026, 9, 15, 0))
        let paid = RecurrenceRuleSnapshot.test(
            startDate: date(2026, 1, 15, 0), lastMaterializedDate: date(2026, 9, 15, 0),
            autoRecord: false, amount: -240, category: "Loan"
        )
        #expect(UpcomingCharge.timeline(rules: [paid], now: now, calendar: utc).isEmpty)
    }

    /// Regression (manual test): a rule created and stopped the same day, after its only charge
    /// was recorded, kept showing as "Today" in Plan.
    @Test func ruleStoppedRightAfterItsOnlyChargeIsGone() {
        let rule = RecurrenceRuleSnapshot.test(
            startDate: date(2026, 10, 3, 18), endDate: date(2026, 10, 3, 18).addingTimeInterval(200),
            lastMaterializedDate: date(2026, 10, 3, 18), amount: -20, category: "Streaming Services"
        )
        #expect(UpcomingCharge.timeline(rules: [rule], now: date(2026, 10, 3, 20), calendar: utc).isEmpty)
    }
}
