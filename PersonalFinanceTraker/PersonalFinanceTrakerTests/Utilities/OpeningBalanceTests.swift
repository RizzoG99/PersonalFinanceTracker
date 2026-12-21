//
//  OpeningBalanceTests.swift
//  PersonalFinanceTrakerTests
//

import Foundation
import Testing
@testable import PersonalFinanceTraker

/// Opening balance €1,000 on 1 Oct 2026; "now" is 7 Oct at noon.
@Suite("OpeningBalance")
struct OpeningBalanceTests {
    private let calendar = Calendar.current
    private let currencyService = CurrencyService(defaults: UserDefaults(suiteName: "OpeningBalanceTests")!)

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private var now: Date { date(10, 7) }
    private var opening: OpeningBalance { OpeningBalance(amount: 1_000, currencyCode: "EUR", asOf: date(10, 1), now: now, calendar: calendar) }

    private func balance(_ transactions: [TransactionSnapshot], _ opening: OpeningBalance? = nil) -> Decimal {
        (opening ?? self.opening).balance(transactions: transactions, currencyService: currencyService, now: now)
    }

    @Test func pastDayAnchorsAtStartOfNextDay() {
        #expect(opening.anchor == date(10, 2, 0))
        #expect(opening.day == date(10, 1, 0))
    }

    @Test func todayAnchorsAtNow() {
        let today = OpeningBalance(amount: 500, currencyCode: "EUR", asOf: date(10, 7, 0), now: now, calendar: calendar)
        #expect(today.anchor == now)
        #expect(today.day == date(10, 7, 0))
    }

    @Test func addsOnlyTransactionsAfterTheAnchor() {
        let result = balance([
            .test(timestamp: date(10, 1, 18), amount: -50, category: "Food"), // already in the bank figure
            .test(timestamp: date(10, 3), amount: -200, category: "Food"),
            .test(timestamp: date(10, 5), amount: 300, category: "Salary"),
        ])
        #expect(result == 1_100)
    }

    @Test func midnightTransactionOfTheNextDayCounts() {
        #expect(balance([.test(timestamp: date(10, 2, 0), amount: -40, category: "Food")]) == 960)
    }

    @Test func futureDatedTransactionsAreIgnored() {
        #expect(balance([.test(timestamp: date(10, 9), amount: -100, category: "Food")]) == 1_000)
    }

    @Test func todayOpeningIgnoresWhatWasRecordedEarlierToday() {
        let today = OpeningBalance(amount: 500, currencyCode: "EUR", asOf: now, now: now, calendar: calendar)
        #expect(balance([.test(timestamp: date(10, 7, 9), amount: -20, category: "Food")], today) == 500)
    }

    @Test func goalTransfersReduceTheBalance() {
        let transfer = TransactionSnapshot.test(timestamp: date(10, 3), amount: -200, category: "→ Holiday", goalId: UUID())
        #expect(balance([transfer]) == 800)
    }

    @Test func foreignCurrencyIsConvertedToBase() {
        let usd = TransactionSnapshot.test(timestamp: date(10, 3), amount: -108, category: "Food", currencyCode: "USD")
        let expected = 1_000 + currencyService.convertToBase(-108, from: "USD")
        #expect(balance([usd]) == expected)
        #expect(expected != 892) // actually converted, not added as-is
    }

    @Test func changingTheBaseCurrencyConvertsTheOpeningAmount() {
        let suite = "OpeningBalanceTests.currency"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = CurrencyService(defaults: defaults)
        service.setBaseCurrency("USD")
        let expense = TransactionSnapshot.test(timestamp: date(10, 3), amount: -100, category: "Food", currencyCode: "EUR")
        #expect(opening.amountInBase(service) == 1_080)
        #expect(opening.balance(transactions: [expense], currencyService: service, now: now) == 972)
    }
}

@MainActor
@Suite(.serialized)
struct OpeningBalanceSettingsTests {
    private func reset() { UserDefaults.standard.removeObject(forKey: "openingBalance") }

    @Test func roundTripsExactly() {
        reset()
        let settings = AppSettings()
        #expect(settings.openingBalance == nil)
        let value = OpeningBalance(amount: Decimal(string: "1234.56")!, currencyCode: "EUR", asOf: .now.addingTimeInterval(-3 * 86_400))
        settings.openingBalance = value
        #expect(AppSettings().openingBalance == value)
        #expect(AppSettings.storedOpeningBalance?.amount == Decimal(string: "1234.56")!)
        reset()
    }

    @Test func nilClearsTheStoredValue() {
        reset()
        let settings = AppSettings()
        settings.openingBalance = OpeningBalance(amount: 10, currencyCode: "EUR", asOf: .now)
        settings.openingBalance = nil
        #expect(UserDefaults.standard.object(forKey: "openingBalance") == nil)
        #expect(AppSettings().openingBalance == nil)
    }
}
