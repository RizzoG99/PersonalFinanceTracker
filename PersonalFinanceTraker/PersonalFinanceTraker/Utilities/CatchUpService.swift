//
//  CatchUpService.swift
//  PersonalFinanceTraker
//

import Foundation

/// Which recent days still need a check-in (#494): no transaction and no "No spending".
/// A forgiving second chance for a missed day, which works with notifications off.
enum CatchUpService {
    /// Cap on the list: a longer one would feel like a chore, not a catch-up.
    static let windowDays = 7

    /// An empty add form dated to a missed day. Noon, so a timezone shift can't move it to the
    /// day before; the amount and category stay for the user to fill in.
    static func draft(for day: Date, calendar: Calendar = .current) -> TransactionDraft {
        TransactionDraft(
            amount: 0,
            transactionType: .expense,
            categoryName: "",
            note: "",
            currencyCode: UserDefaults.standard.string(forKey: "app_base_currency") ?? "EUR",
            date: calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
        )
    }

    /// Missed days of the last `windowDays`, newest first, as the start of each day. Today is
    /// excluded (it has its own check-in) and so is anything before the first logged day:
    /// a new user has nothing to catch up on.
    static func missedDays(
        transactions: [TransactionSnapshot],
        noSpendDateKeys: Set<String>,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Date] {
        guard let first = transactions.map(\.timestamp).min() else { return [] }
        let firstDay = calendar.startOfDay(for: first)
        let loggedKeys = Set(transactions.map { DailyCheckInService.dateKey(for: $0.timestamp, calendar: calendar) })
        let today = calendar.startOfDay(for: now)
        return (1...windowDays).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today),
                  day >= firstDay else { return nil }
            let key = DailyCheckInService.dateKey(for: day, calendar: calendar)
            return loggedKeys.contains(key) || noSpendDateKeys.contains(key) ? nil : day
        }
    }
}
