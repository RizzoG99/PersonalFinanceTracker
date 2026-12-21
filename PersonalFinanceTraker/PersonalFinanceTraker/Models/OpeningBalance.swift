import Foundation

/// "I had €X on date Y" (#197): the starting point of Home's real balance.
/// Entering what the bank shows now replaces it — that's how drift gets reconciled.
struct OpeningBalance: Codable, Equatable, Sendable {
    let amount: Decimal
    /// The base currency when it was entered, so a later change converts the amount.
    let currencyCode: String
    /// Transactions at or after this moment count towards the balance.
    let anchor: Date
    /// The day the user picked, for display.
    let day: Date

    /// Today → from now on (what's already recorded today is in the bank figure);
    /// a past day → from the start of the next day, so midnight-stamped imports of that day count.
    init(amount: Decimal, currencyCode: String, asOf day: Date, now: Date = .now, calendar: Calendar = .current) {
        self.amount = amount
        self.currencyCode = currencyCode
        self.day = calendar.startOfDay(for: day)
        self.anchor = calendar.isDate(day, inSameDayAs: now)
            ? now
            : calendar.date(byAdding: .day, value: 1, to: self.day)!
    }

    /// The opening amount in the current base currency.
    func amountInBase(_ currencyService: CurrencyService) -> Decimal {
        currencyService.convertToBase(amount, from: currencyCode)
    }

    /// Opening amount plus everything recorded since the anchor; goal transfers reduce it
    /// like any other outflow, so it mirrors the current account.
    func balance(transactions: [TransactionSnapshot], currencyService: CurrencyService, now: Date) -> Decimal {
        transactions.reduce(amountInBase(currencyService)) { total, tx in
            guard tx.timestamp >= anchor, tx.timestamp <= now else { return total }
            return total + currencyService.convertToBase(tx.amount, from: tx.currencyCode)
        }
    }
}
