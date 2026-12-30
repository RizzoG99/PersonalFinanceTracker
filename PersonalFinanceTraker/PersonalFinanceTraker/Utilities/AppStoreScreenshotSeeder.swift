//
//  AppStoreScreenshotSeeder.swift
//  PersonalFinanceTraker
//

#if DEBUG
import Foundation
import SwiftData

/// `-seedAppStoreScreenshots` replaces the store with the data on the App Store screenshots
/// (`scripts/app-store-screenshots`), in Italian or English after the app's language. No real
/// brands or people. Dates are relative to today, which lands 12 days into the pay cycle.
@MainActor
enum AppStoreScreenshotSeeder {
    static func seedIfRequested(in container: ModelContainer) {
        guard ProcessInfo.processInfo.arguments.contains("-seedAppStoreScreenshots") else { return }
        let isItalian = Bundle.main.preferredLocalizations.first?.hasPrefix("it") == true
        func text(_ italian: String, _ english: String) -> String { isItalian ? italian : english }

        let context = container.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)
        try? context.delete(model: TravelModel.self)

        let calendar = Calendar.current
        let anchor = calendar.date(byAdding: .day, value: -12, to: .now)!
        let startDay = min(calendar.component(.day, from: anchor), 28)
        UserDefaults.standard.set(startDay, forKey: "payCycleStartDay")
        let cycleStart = PayCycleService.financialMonthStart(for: .now, startDay: startDay, calendar: calendar)

        let categories = (try? context.fetch(FetchDescriptor<CategoryModel>())) ?? []
        let budgets: [String: Decimal] = [
            "Groceries": 320, "Restaurants": 150, "Coffee & Drinks": 40, "Clothing": 120, "Entertainment": 60,
        ]
        for category in categories where category.transactionType == .expense {
            category.monthlyBudget = budgets[category.name]
        }

        func date(_ day: Int, _ cyclesAgo: Int, hour: Int = 8) -> Date {
            let start = calendar.date(byAdding: .month, value: -cyclesAgo, to: cycleStart)!
            return calendar.date(byAdding: DateComponents(day: day, hour: hour), to: start)!
        }
        func add(
            _ amount: Decimal, _ category: String, _ note: String, day: Int, cyclesAgo: Int = 0, hour: Int = 8,
            goalId: UUID? = nil, travelId: UUID? = nil, ruleId: UUID? = nil
        ) {
            let timestamp = date(day, cyclesAgo, hour: hour)
            guard timestamp <= .now else { return }
            context.insert(TransactionModel(
                timestamp: timestamp, amount: amount, note: note, category: category,
                categoryModel: categories.first { $0.name == category },
                goalId: goalId, travelId: travelId, recurrenceRuleId: ruleId
            ))
        }

        let trip = GoalModel(
            name: text("Viaggio in Giappone", "Japan trip"), targetAmount: 3000,
            colorToken: "categoryIndigo", iconName: GoalIcon.vacation.rawValue
        )
        let fund = GoalModel(
            name: text("Fondo emergenze", "Emergency fund"), targetAmount: 5000,
            colorToken: "categoryAmber", iconName: GoalIcon.emergency.rawValue
        )
        for goal in [trip, fund] {
            goal.createdAt = date(0, 6)
            context.insert(goal)
        }

        // Fixed costs: each has its rule and six cycles of linked payments, so nothing is left for
        // the fixed-expense detector to suggest. Those after day 12 are what's coming up.
        let fixed: [(amount: Decimal, category: String, note: String, day: Int, goal: GoalModel?)] = [
            (2150, "Salary", text("Stipendio", "Salary"), 0, nil),
            (-620, "Rent/Mortgage", text("Affitto", "Rent"), 1, nil),
            (-200, "→ \(trip.name)", "", 2, trip),
            (-100, "→ \(fund.name)", "", 2, fund),
            (-35, "Gym & Fitness", text("Palestra", "Gym"), 14, nil),
            (-27.90, "Internet", text("Internet casa", "Home internet"), 16, nil),
            (-62, "Utilities", text("Luce e gas", "Electricity and gas"), 19, nil),
            (-9.99, "Phone Bill", text("Telefono", "Phone"), 21, nil),
        ]
        for item in fixed {
            let lastPaid = item.day <= 12 ? date(item.day, 0) : date(item.day, 1)
            let rule = RecurrenceRule(
                frequency: .monthly, interval: 1, startDate: date(item.day, 6), lastMaterializedDate: lastPaid,
                amount: item.amount, note: item.note, category: item.category, currencyCode: "EUR", goalId: item.goal?.id,
                categoryModel: categories.first { $0.name == item.category }
            )
            context.insert(rule)
            for cyclesAgo in 0...6 {
                add(item.amount, item.category, item.note, day: item.day, cyclesAgo: cyclesAgo,
                    goalId: item.goal?.id, ruleId: rule.id)
            }
        }

        // Six earlier cycles of everyday spending. No notes, or the
        // fixed-expense detector would take the repeats for bills.
        let factors: [Decimal] = [0.82, 1.17, 0.94, 1.31, 0.88, 1.08]
        for (index, factor) in factors.enumerated() {
            let cyclesAgo = index + 1
            for (offset, day) in [3, 9, 15, 22].enumerated() {
                add(-(48 + Decimal(offset) * 13) * factor, "Groceries", "", day: day + index % 3, cyclesAgo: cyclesAgo)
            }
            add(-38 * factor, "Restaurants", "", day: 5 + index % 4, cyclesAgo: cyclesAgo)
            add(-54 * factor, "Restaurants", "", day: 18 + index % 4, cyclesAgo: cyclesAgo)
            add(-46 * factor, "Clothing", "", day: 11 + index % 5, cyclesAgo: cyclesAgo)
            add(-22 * factor, "Entertainment", "", day: 20 + index % 3, cyclesAgo: cyclesAgo)
            add(-19 * factor, "Public Transport", "", day: 7 + index % 5, cyclesAgo: cyclesAgo)
            add(-150 * factor, "Travel", "", day: 4 + index % 3, cyclesAgo: cyclesAgo)
        }

        let lisbon = TravelModel(name: text("Weekend a Lisbona", "Lisbon weekend"))
        context.insert(lisbon)
        add(-78, "Travel", text("Volo", "Flight"), day: 5, hour: 9, travelId: lisbon.id)
        add(-84, "Travel", "Hotel", day: 6, hour: 15, travelId: lisbon.id)
        add(-34.50, "Restaurants", text("Cena in centro", "Dinner in town"), day: 6, hour: 20, travelId: lisbon.id)
        add(-12.40, "Public Transport", text("Tram e metro", "Tram and metro"), day: 7, hour: 10, travelId: lisbon.id)

        add(-64.30, "Groceries", text("Spesa al mercato", "Market"), day: 3)
        add(-2.80, "Coffee & Drinks", text("Cappuccino", "Cappuccino"), day: 4)
        add(-41.75, "Groceries", text("Spesa al mercato", "Market"), day: 8)
        add(-28, "Restaurants", text("Pizza con amici", "Pizza with friends"), day: 9, hour: 20)
        add(-39.90, "Clothing", text("Maglione", "Jumper"), day: 10, hour: 16)
        add(-18, "Entertainment", text("Cinema", "Cinema"), day: 11, hour: 21)
        add(-3.20, "Coffee & Drinks", text("Caffè e cornetto", "Coffee and croissant"), day: 11)
        add(-23.60, "Groceries", text("Frutta e verdura", "Fruit and vegetables"), day: 12, hour: 0)
        try? context.save()
    }
}
#endif
