//
//  PersonalFinanceTrakerApp.swift
//  PersonalFinanceTracker
//
//  Created by Gabriele Rizzo on 03/09/25.
//

import SwiftUI
import SwiftData
import TipKit
import UIKit
import UserNotifications

@main
struct PersonalFinanceTrakerApp: App {

    // Base color set as the window background so the system launch-screen →
    // SwiftUI transition never flashes. Reads the LaunchBackground colorset so the
    // window, the launch screen and AppBackground's base can never drift apart.
    init() {
        UIWindow.appearance().backgroundColor = UIColor(named: "LaunchBackground")
        // First: it resets the app's settings, which everything below may read or seed.
        skipOnboardingIfRequested()
        seedMemberSinceDateIfNeeded()
        UNUserNotificationCenter.current().delegate = NotificationTapHandler.shared
        configureTips()
        seedSampleDataIfRequested()
        seedPendingCheckInIfRequested()
        seedCatchUpDaysIfRequested()
        seedSpendingAnomalyIfRequested()
        seedBudgetBoundaryExpenseIfRequested()
        seedFixedExpenseCardsIfRequested()
        seedMonthCardIfRequested()
        PerformanceAuditDataSeeder.seedIfRequested(in: AppContainer.shared)
        seedRecurringRulesIfRequested()
        seedMonthlyRecapIfRequested()
        seedGoalProjectionsIfRequested()
        seedOpeningBalanceIfRequested()
        seedAISummaryIfRequested()
        #if DEBUG
        AppStoreScreenshotSeeder.seedIfRequested(in: AppContainer.shared)
        #endif
    }

    // MARK: - Properties

    /// Shared model container for SwiftData persistence
    var sharedModelContainer: ModelContainer = AppContainer.shared

    /// Alert state for container creation errors
    @State private var containerErrorMessage: String?

    /// Drives the window appearance applied below. Key must match
    /// `ProfileAppearanceSection`.
    @AppStorage("app_theme_mode") private var themeMode: ThemeMode = .auto
    @AppStorage("pending_widget_destination") private var pendingWidgetDestination = ""

    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            AuthenticationWrapper(modelContainer: sharedModelContainer)
                // Single place the app's appearance is declared. Eight views used to
                // pin `.preferredColorScheme(.dark)` on their own bodies, which meant a
                // descendant silently overrode any app-level choice.
                //
                // Both mechanisms, because neither covers the whole app alone:
                // `.preferredColorScheme` restyles the SwiftUI hierarchy including
                // system chrome (the floating tab bar, glass toolbar buttons) but
                // does not reach an already-presented sheet; the window trait reaches
                // presented containers but leaves that chrome untouched. Same value
                // from the same source, so they cannot disagree.
                .preferredColorScheme(themeMode.colorScheme)
                .onChange(of: themeMode, initial: true) { _, mode in
                    applyAppearance(mode)
                }
                .alert("Data Access Error", isPresented: .constant(containerErrorMessage != nil)) {
                    Button("OK") {
                        containerErrorMessage = nil
                    }
                } message: {
                    if let message = containerErrorMessage {
                        Text(message)
                    }
                }
                .onAppear {
                    containerErrorMessage = AppContainer.containerErrorMessage
                }
                .onOpenURL { url in
                    guard url.scheme == AppIdentity.urlScheme else { return }
                    switch url.host {
                    case "add-transaction":
                        PendingTransactionIntent.shared.shouldPresentAdd = true
                    case "review-transaction":
                        guard let request = PendingHabitTemplateRequest(widgetURL: url) else { return }
                        PendingHabitTemplateStore.save(request)
                        PendingTransactionIntent.shared.shouldReviewHabitTemplate = true
                    case "scan-receipt":
                        PendingTransactionIntent.shared.shouldScanReceipt = true
                    case "insights", "home":
                        pendingWidgetDestination = url.host ?? ""
                    default:
                        break
                    }
                }
        }
        .modelContainer(sharedModelContainer)
    }
}

extension PersonalFinanceTrakerApp {
    /// `-skipOnboarding` opens a clean install straight on Home, so scenario UI tests don't
    /// tap through PIN setup, name entry, the iCloud restore prompt and What's New: the app
    /// sets a PIN, `AuthenticationWrapper` unlocks, `FeatureDiscoveryCoordinator` stays quiet.
    /// Simulator Debug builds only — it sets a known PIN and unlocks, so a debug build on a
    /// real phone must never honour it (same rule as `PerformanceAuditDataSeeder`).
    static var skipsOnboarding: Bool {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains("-skipOnboarding")
        #else
        false
        #endif
    }
}

// MARK: - Private Extensions

private extension PersonalFinanceTrakerApp {

    /// Pushes the chosen appearance onto every window in the scene. `.unspecified`
    /// hands control back to the system, which is what Auto means.
    @MainActor
    func applyAppearance(_ mode: ThemeMode) {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            // A presented (not embedded) controller reliably re-renders when its
            // override is set to a *concrete* .light/.dark — that's the path Light
            // and Dark already use. Setting `.unspecified` on a presented controller
            // removes the override but doesn't reliably force it to re-resolve from
            // its ambient trait, so Auto needs a resolved concrete value here too.
            // The window itself keeps `.unspecified` for Auto — the root hierarchy
            // (not a presented controller) does track system changes live via that.
            let resolvedForPresented: UIUserInterfaceStyle =
                mode == .auto ? windowScene.traitCollection.userInterfaceStyle : mode.uiStyle
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = mode.uiStyle
                var presented = window.rootViewController?.presentedViewController
                while let controller = presented {
                    controller.overrideUserInterfaceStyle = resolvedForPresented
                    presented = controller.presentedViewController
                }
            }
        }
    }

    func seedMemberSinceDateIfNeeded() {
        let key = "member_since_timestamp"
        guard UserDefaults.standard.double(forKey: key) == 0 else { return }
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: key)
    }

    /// Must run before `AuthenticationWrapper` reads `pin_setup_complete`; see `skipsOnboarding`.
    func skipOnboardingIfRequested() {
        guard Self.skipsOnboarding else { return }
        let defaults = UserDefaults.standard
        // Every scenario test starts from default settings: `scripts/xcb scenarios` only
        // reinstalls once per pass, so a theme or first-run flag one test sets would
        // otherwise leak into the next. Launch arguments live in another domain and survive.
        if let bundleID = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: bundleID)
        }
        try? PINService().setPIN("1234")
        defaults.set(true, forKey: "pin_setup_complete")
        defaults.set(false, forKey: "biometric_lock_enabled")
        defaults.set("Alex", forKey: "user_full_name")
        defaults.set(true, forKey: "feature_discovery_has_completed_tour")
    }

    /// `-seedSampleData` replaces the store with `SampleData`'s fixed set so the
    /// screenshot pass (`scripts/screenshots`) always shoots the same populated app.
    /// `AppContainer` seeds default categories on every launch, and
    /// `populateModelContext` no-ops when any category exists, so the wipe comes first.
    @MainActor
    func seedSampleDataIfRequested() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-seedSampleData") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: CategoryModel.self)
        try? context.save()
        SampleData.populateModelContext(context)
        // SampleData sets no budgets, which leaves the Budgets screen reading
        // "No limit" for every row — true, but it shows nothing about the feature.
        let budgets: [String: Decimal] = [
            "Groceries": 400, "Restaurants": 200, "Coffee & Drinks": 60,
            "Gas": 150, "Streaming Services": 40, "Clothing": 120,
        ]
        let categories = (try? context.fetch(FetchDescriptor<CategoryModel>())) ?? []
        for category in categories {
            category.monthlyBudget = budgets[category.name]
        }
        try? context.save()
        #endif
    }

    /// `-seedPendingCheckIn` (#215) leaves Financial Pulse pending with every button on it:
    /// nothing dated today, two daily habits (≥3 days each, so two quick templates and the
    /// secondary "New transaction") and ≥3 logged days, which shows the reminder prompt.
    /// Rules go too, so none materialises a payment today.
    @MainActor
    func seedPendingCheckInIfRequested() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-seedPendingCheckIn") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int, hour: Int) -> Date {
            calendar.date(byAdding: DateComponents(day: -offset, hour: hour), to: today)!
        }
        for offset in 1...4 {
            context.insert(TransactionModel(timestamp: day(offset, hour: 9), amount: -3.5, note: "Morning coffee", category: "Coffee & Drinks"))
        }
        for offset in 1...3 {
            context.insert(TransactionModel(timestamp: day(offset, hour: 8), amount: -2, note: "Bus ticket", category: "Public Transport"))
        }
        try? context.save()
        #endif
    }

    /// `-seedCatchUpDays` (#494) logs a transaction on 1, 3, 4, 5 and 7 days ago and nothing
    /// today: of the last week exactly 2 and 6 days ago are missed, which is what Home's
    /// catch-up list must show. The oldest logged day is 7 days back, so nothing before it counts.
    @MainActor
    func seedCatchUpDaysIfRequested() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-seedCatchUpDays") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        for offset in [1, 3, 4, 5, 7] {
            let date = calendar.date(byAdding: DateComponents(day: -offset, hour: 9), to: today)!
            context.insert(TransactionModel(timestamp: date, amount: -3.5, note: "Morning coffee", category: "Coffee & Drinks"))
        }
        try? context.save()
        #endif
    }

    /// `-seedSpendingAnomaly` (#266) adds a spike to the current cycle's fourth week and a
    /// transaction today, which completes the check-in: Home's anomaly callout needs both, and
    /// `SampleData`'s dates, relative to today, only give them on some days.
    @MainActor
    func seedSpendingAnomalyIfRequested() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-seedSpendingAnomaly") else { return }
        let context = AppContainer.shared.mainContext
        let calendar = Calendar.current
        let cycleStart = PayCycleService.financialMonthStart(for: .now, startDay: AppSettings.storedStartDay, calendar: calendar)
        for (dayOffset, amount) in [(0, Decimal(-200)), (8, -200), (15, -200), (22, -5000)] {
            let date = calendar.date(byAdding: .day, value: dayOffset, to: cycleStart)!
            context.insert(TransactionModel(timestamp: date, amount: amount, note: "Weekly groceries", category: "Groceries"))
        }
        context.insert(TransactionModel(timestamp: .now, amount: -5, note: "Morning coffee", category: "Coffee & Drinks"))
        try? context.save()
        #endif
    }

    /// `-seedFixedExpenseCards` replaces transactions, recurring rules and goals with every
    /// fixed-expense card state (#206): two missed payments (an expense and a goal transfer)
    /// and four suggestions, one with a varying amount — more than Plan shows inline, so
    /// "Review N more" appears too. Dates are relative to today, so it works any day.
    @MainActor
    func seedFixedExpenseCardsIfRequested() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-seedFixedExpenseCards") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)
        UserDefaults.standard.removeObject(forKey: "dismissedRecurrencePatterns")

        let calendar = Calendar.current
        func monthsAgo(_ months: Int, plusDays days: Int) -> Date {
            let date = calendar.date(byAdding: .month, value: -months, to: .now)!
            return calendar.date(byAdding: .day, value: -days, to: date)!
        }

        // Missed: forecast-only rules whose last due date (~10 days ago) has no payment.
        // `-fixedExpenseSuggestionsOnly` (#214) leaves them out: suggestions with no rules at all.
        if !ProcessInfo.processInfo.arguments.contains("-fixedExpenseSuggestionsOnly") {
            let goal = GoalModel(name: "Emergency fund", targetAmount: 5000)
            context.insert(goal)
            let cursor = monthsAgo(1, plusDays: 10)
            context.insert(RecurrenceRule(
                frequency: .monthly, interval: 1, startDate: cursor, lastMaterializedDate: cursor,
                autoRecord: false, amount: -35, note: "Palestra", category: "Gym & Fitness", currencyCode: "EUR"
            ))
            // `-goalTransferNotDue` (#471): the transfer's next date is still ahead, nothing missed.
            let goalCursor = ProcessInfo.processInfo.arguments.contains("-goalTransferNotDue")
                ? monthsAgo(1, plusDays: -10) : cursor
            context.insert(RecurrenceRule(
                frequency: .monthly, interval: 1, startDate: goalCursor, lastMaterializedDate: goalCursor,
                autoRecord: false, amount: -200, note: "", category: "→ Emergency fund", currencyCode: "EUR", goalId: goal.id
            ))
        }
        // `-goalTransferSuggestion` (#471): two identical transfers into a goal and no rule, so
        // Plan suggests planning for the transfer.
        if ProcessInfo.processInfo.arguments.contains("-goalTransferSuggestion") {
            let goal = GoalModel(name: "Holiday", targetAmount: 2000)
            context.insert(goal)
            for months in [2, 1] {
                context.insert(TransactionModel(
                    timestamp: monthsAgo(months, plusDays: -5),
                    amount: -200, note: "", category: "→ Holiday", goalId: goal.id
                ))
            }
        }
        // `-clearBudgets` (#214): with no rules either, iPhone Plan shows its welcome state.
        if ProcessInfo.processInfo.arguments.contains("-clearBudgets") {
            for category in (try? context.fetch(FetchDescriptor<CategoryModel>())) ?? [] {
                category.monthlyBudget = nil
            }
        }

        // Suggestions: monthly series whose next payment is still a few days away.
        let series: [(note: String, category: String, amounts: [Decimal])] = [
            ("Netflix", "Streaming Services", [-13.99, -13.99]),
            ("Affitto", "Rent/Mortgage", [-650, -650]),
            ("Fastweb", "Internet", [-29.95, -29.95]),
            ("Enel", "Utilities", [-80, -86, -83]),
        ]
        for (note, category, amounts) in series {
            for (index, amount) in amounts.enumerated() {
                context.insert(TransactionModel(
                    timestamp: monthsAgo(amounts.count - index, plusDays: -5),
                    amount: amount, note: note, category: category
                ))
            }
        }
        try? context.save()
        #endif
    }

    /// `-seedRecurringRules <1|2>` (#253) replaces recurring rules with "Rule A" (and "Rule B"),
    /// each with a transaction from an hour ago, so it sits at the top of Activity. Runs after the
    /// performance seeder, which deletes rules and transactions.
    /// With `-rulesStartToday` (#472) they start late today and nothing is recorded: a rule saved
    /// earlier with a future start, on its first day.
    /// With `-rulesDueSoon` (#491) they were last recorded almost a month ago, so they are due
    /// again in a few days and Home shows "Next 7 days".
    @MainActor
    func seedRecurringRulesIfRequested() {
        #if DEBUG
        let count = UserDefaults.standard.integer(forKey: "seedRecurringRules")
        guard count > 0 else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: RecurrenceRule.self)
        let startsToday = ProcessInfo.processInfo.arguments.contains("-rulesStartToday")
        var date = startsToday
            ? Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: .now)!
            : Date.now.addingTimeInterval(-3600)
        if ProcessInfo.processInfo.arguments.contains("-rulesDueSoon") {
            date = Calendar.current.date(byAdding: DateComponents(month: -1, day: 3), to: .now)!
        }
        for (index, title) in ["Rule A", "Rule B"].prefix(count).enumerated() {
            let rule = RecurrenceRule(
                frequency: .monthly, interval: 1, startDate: date, lastMaterializedDate: startsToday ? nil : date,
                amount: -10, note: title, category: "Streaming Services", currencyCode: "EUR"
            )
            context.insert(rule)
            if startsToday { continue }
            // A second apart: Activity sorts by timestamp alone, so equal ones can swap between runs.
            context.insert(TransactionModel(
                timestamp: date.addingTimeInterval(Double(index)), amount: -10, note: title,
                category: "Streaming Services", recurrenceRuleId: rule.id
            ))
        }
        try? context.save()
        #endif
    }

    /// `-seedMonthCard <state>` replaces transactions, rules and goals with three ordinary
    /// earlier pay cycles plus a current one in the requested Home month card state (#191):
    /// `-seedBudgetBoundaryExpense <lastDay|nextCycle>` (#342), on top of `-seedSampleData`:
    /// `lastDay` adds Streaming Services €100 at noon on the current cycle's last day;
    /// `nextCycle` adds it at noon on the next cycle's first day, plus Clothing €200 at noon on
    /// this cycle's first day as a control that must show on Home's budget card. Either date
    /// can be in the future, which the Add form refuses, hence a seed.
    @MainActor
    func seedBudgetBoundaryExpenseIfRequested() {
        #if DEBUG
        guard let state = UserDefaults.standard.string(forKey: "seedBudgetBoundaryExpense") else { return }
        let context = AppContainer.shared.mainContext
        let calendar = Calendar.current
        let cycleStart = PayCycleService.financialMonthStart(for: .now, startDay: AppSettings.storedStartDay, calendar: calendar)
        let nextStart = calendar.date(byAdding: .month, value: 1, to: cycleStart)!
        func noon(_ day: Date) -> Date { calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day)! }

        if state == "lastDay" {
            let lastDay = calendar.date(byAdding: .day, value: -1, to: nextStart)!
            context.insert(TransactionModel(timestamp: noon(lastDay), amount: -100, note: "", category: "Streaming Services"))
        } else {
            context.insert(TransactionModel(timestamp: noon(nextStart), amount: -100, note: "", category: "Streaming Services"))
            context.insert(TransactionModel(timestamp: noon(cycleStart), amount: -200, note: "", category: "Clothing"))
        }
        try? context.save()
        #endif
    }

    /// `onTrack` (with a goal transfer), `faster`, `building`, `noIncome`, `overspent`, `hidden`.
    /// It also moves the pay-cycle start day so today is 12 days in (3 for `building`).
    @MainActor
    func seedMonthCardIfRequested() {
        #if DEBUG
        guard let state = UserDefaults.standard.string(forKey: "seedMonthCard") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)

        let calendar = Calendar.current
        let elapsed = state == "building" ? 3 : 12
        let anchor = calendar.date(byAdding: .day, value: -elapsed, to: .now)!
        let startDay = min(calendar.component(.day, from: anchor), 28)
        UserDefaults.standard.set(startDay, forKey: "payCycleStartDay")
        let cycleStart = PayCycleService.financialMonthStart(for: .now, startDay: startDay, calendar: calendar)
        let daysIn = calendar.dateComponents([.day], from: cycleStart, to: .now).day ?? elapsed

        func add(_ amount: Decimal, _ category: String, day: Int, cyclesAgo: Int, goalId: UUID? = nil) {
            // The current cycle only gets what has already happened.
            guard cyclesAgo > 0 || day < daysIn else { return }
            let start = calendar.date(byAdding: .month, value: -cyclesAgo, to: cycleStart)!
            let date = calendar.date(byAdding: .hour, value: 10, to: calendar.date(byAdding: .day, value: day, to: start)!)!
            context.insert(TransactionModel(timestamp: date, amount: amount, note: "", category: category, goalId: goalId))
        }
        func usualCycle(_ cyclesAgo: Int, income: Decimal? = 2000) {
            if let income { add(income, "Salary", day: 0, cyclesAgo: cyclesAgo) }
            add(-650, "Rent/Mortgage", day: 1, cyclesAgo: cyclesAgo)
            for day in [2, 6, 10, 14, 18, 22] { add(-60, "Groceries", day: day, cyclesAgo: cyclesAgo) }
            for day in [4, 11, 20] { add(-30, "Restaurants", day: day, cyclesAgo: cyclesAgo) }
            for day in [3, 15] { add(-40, "Gas", day: day, cyclesAgo: cyclesAgo) }
        }

        for cyclesAgo in 1...3 { usualCycle(cyclesAgo) }
        switch state {
        case "onTrack":
            usualCycle(0)
            let goal = GoalModel(name: "Emergency fund", targetAmount: 5000)
            context.insert(goal)
            add(-200, "→ Emergency fund", day: 2, cyclesAgo: 0, goalId: goal.id)
        case "faster", "overspent":
            usualCycle(0, income: state == "faster" ? 2000 : 800)
            for day in [5, 7, 9] { add(-55, "Restaurants", day: day, cyclesAgo: 0) }
            add(-90, "Gas", day: 8, cyclesAgo: 0)
        case "building":
            usualCycle(0)
        case "noIncome":
            usualCycle(0, income: nil)
        default: // "hidden": nothing this cycle
            break
        }
        try? context.save()
        #endif
    }

    /// `-seedOpeningBalance <state>` replaces transactions with a few before and after an
    /// opening balance of €1,500 set ten days ago (#197): `set` → Home shows €1,234.00,
    /// `negative` → −€120.00.
    @MainActor
    func seedOpeningBalanceIfRequested() {
        #if DEBUG
        guard let state = UserDefaults.standard.string(forKey: "seedOpeningBalance") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        // Leftover rules from other seeds would materialize after the anchor and skew €1,234.
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)

        let calendar = Calendar.current
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .hour, value: 10, to: calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: .now))!)!
        }
        // Before the opening day's end: already in the bank figure, ignored.
        context.insert(TransactionModel(timestamp: day(-12), amount: 2_000, note: "", category: "Salary"))
        context.insert(TransactionModel(timestamp: day(-10), amount: -80, note: "", category: "Groceries"))
        // After: 1,500 − 650 − 96 + 480 = 1,234.
        context.insert(TransactionModel(timestamp: day(-8), amount: -650, note: "", category: "Rent/Mortgage"))
        context.insert(TransactionModel(timestamp: day(-5), amount: -96, note: "", category: "Groceries"))
        context.insert(TransactionModel(timestamp: day(-2), amount: 480, note: "", category: "Freelance"))
        if state == "negative" {
            context.insert(TransactionModel(timestamp: day(-1), amount: -1_354, note: "", category: "Car Maintenance"))
        }
        try? context.save()

        // The salary is always in the current cycle, so Safe to Spend has a figure on any date.
        UserDefaults.standard.set(min(28, calendar.component(.day, from: day(-12))), forKey: "payCycleStartDay")
        if let data = try? JSONEncoder().encode(OpeningBalance(amount: 1_500, currencyCode: "EUR", asOf: day(-10))) {
            UserDefaults.standard.set(data, forKey: "openingBalance")
        }
        #endif
    }

    /// `-seedMonthlyRecap <state>` replaces transactions, rules and goals so a pay cycle closed
    /// yesterday (#193): `full` (all four lines — less spent, higher savings rate, Restaurants
    /// cut, Netflix added and the gym stopped, Spotify confirmed late but paid all along),
    /// `quiet` (same as the cycle before: one "about the same" line), `firstCycle` (no earlier
    /// cycle: totals only). Moves the pay-cycle start day so today is the cycle's second day.
    @MainActor
    func seedMonthlyRecapIfRequested() {
        #if DEBUG
        guard let state = UserDefaults.standard.string(forKey: "seedMonthlyRecap") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)

        let calendar = Calendar.current
        let anchor = calendar.date(byAdding: .day, value: -1, to: .now)!
        let startDay = min(calendar.component(.day, from: anchor), 28)
        UserDefaults.standard.set(startDay, forKey: "payCycleStartDay")
        let cycleStart = PayCycleService.financialMonthStart(for: .now, startDay: startDay, calendar: calendar)
        func date(day: Int, cyclesAgo: Int) -> Date {
            let start = calendar.date(byAdding: .month, value: -cyclesAgo, to: cycleStart)!
            return calendar.date(byAdding: .hour, value: 10, to: calendar.date(byAdding: .day, value: day, to: start)!)!
        }
        func add(_ amount: Decimal, _ category: String, day: Int, cyclesAgo: Int, note: String = "") {
            context.insert(TransactionModel(timestamp: date(day: day, cyclesAgo: cyclesAgo), amount: amount, note: note, category: category))
        }
        func cycle(_ cyclesAgo: Int, restaurants: Int = 3, income: Decimal = 2000) {
            add(income, "Salary", day: 0, cyclesAgo: cyclesAgo)
            add(-650, "Rent/Mortgage", day: 1, cyclesAgo: cyclesAgo)
            for day in [2, 6, 10, 14, 18, 22] { add(-60, "Groceries", day: day, cyclesAgo: cyclesAgo) }
            for day in [4, 11, 20, 25, 27].prefix(restaurants) { add(-45, "Restaurants", day: day, cyclesAgo: cyclesAgo) }
        }
        func rule(_ note: String, _ amount: Decimal, start: Date, end: Date? = nil) {
            context.insert(RecurrenceRule(
                frequency: .monthly, interval: 1, startDate: start, endDate: end, lastMaterializedDate: start,
                autoRecord: false, amount: -amount, note: note, category: "Subscriptions", currencyCode: "EUR"
            ))
        }

        switch state {
        case "quiet":
            for cyclesAgo in 1...2 { cycle(cyclesAgo) }
        case "firstCycle":
            cycle(1)
        default: // "full"
            cycle(3, restaurants: 5)
            cycle(2, restaurants: 5)
            cycle(1, restaurants: 1, income: 2100)
            for cyclesAgo in 1...3 { add(-11, "Subscriptions", day: 5, cyclesAgo: cyclesAgo, note: "Spotify") }
            add(-13, "Subscriptions", day: 8, cyclesAgo: 1, note: "Netflix")
            // Spotify confirmed last cycle: the rule starts at its last payment (like Plan's
            // fixed-expense confirmation), yet it was paid all along — not a new cost.
            rule("Spotify", 11, start: date(day: 5, cyclesAgo: 1))
            rule("Netflix", 13, start: date(day: 8, cyclesAgo: 1))
            rule("Gym", 35, start: date(day: 3, cyclesAgo: 3), end: date(day: 15, cyclesAgo: 1))
        }
        // Yesterday's payday, so Home and the next recap notification have something.
        add(2000, "Salary", day: 0, cyclesAgo: 0)
        try? context.save()
        #endif
    }

    /// `-seedGoalProjections YES` replaces transactions, rules and goals with one goal per
    /// projection state (#192), all on one Plan screen: planned pace, recent pace, behind,
    /// on track, deadline with nothing saved, nothing at all, deadline passed, complete.
    /// Dates are relative to today, so it works any day.
    @MainActor
    func seedGoalProjectionsIfRequested() {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "seedGoalProjections") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)

        let calendar = Calendar.current
        func monthsFromNow(_ months: Int) -> Date { calendar.date(byAdding: .month, value: months, to: .now)! }

        @discardableResult
        func goal(
            _ name: String, _ target: Decimal, icon: GoalIcon, color: String, deadline: Date? = nil,
            transfers: [Decimal] = [], monthlyRule: Decimal? = nil
        ) -> GoalModel {
            let goal = GoalModel(name: name, targetAmount: target, deadline: deadline, colorToken: color, iconName: icon.rawValue)
            goal.createdAt = monthsFromNow(-transfers.count)
            context.insert(goal)
            // Oldest first, one a month, the latest 5 days ago — inside the 3-month pace window.
            for (index, amount) in transfers.enumerated() {
                let date = calendar.date(byAdding: .day, value: -5, to: monthsFromNow(index - transfers.count + 1))!
                context.insert(TransactionModel(timestamp: date, amount: -amount, note: "", category: "→ \(name)", goalId: goal.id))
            }
            if let monthlyRule {
                // Next due in 10 days: nothing "missed", nothing due today cluttering Home.
                let start = calendar.date(byAdding: .day, value: 10, to: monthsFromNow(-1))!
                context.insert(RecurrenceRule(
                    frequency: .monthly, interval: 1, startDate: start, lastMaterializedDate: start,
                    amount: -monthlyRule, note: "", category: "→ \(name)", currencyCode: "EUR", goalId: goal.id
                ))
            }
            return goal
        }

        // Two transfers of different amounts each: Plan's fixed-expense detector needs two
        // identical or three similar ones, so the seed doesn't also fill "Check your fixed expenses".
        goal("Japan trip", 3000, icon: .vacation, color: "categoryIndigo", transfers: [1000, 800], monthlyRule: 200)
        goal("New laptop", 1500, icon: .other, color: "categoryTeal", transfers: [200, 250])
        goal("Emergency fund", 3000, icon: .emergency, color: "categoryAmber",
             deadline: monthsFromNow(6), transfers: [600, 400], monthlyRule: 220)
        goal("Christmas gifts", 500, icon: .gift, color: "categoryPink",
             deadline: calendar.date(byAdding: .day, value: 60, to: .now)!, transfers: [180, 120], monthlyRule: 100)
        goal("English course", 900, icon: .courses, color: "categoryPurple", deadline: monthsFromNow(5))
        goal("New bike", 800, icon: .other, color: "categoryGreen")
        goal("Motorbike", 2000, icon: .other, color: "categoryGray",
             deadline: monthsFromNow(-1), transfers: [120, 180])
        goal("Rome weekend", 400, icon: .vacation, color: "categoryIndigo", transfers: [250, 150])
        try? context.save()
        #endif
    }

    /// `-seedAISummary <state>` replaces transactions, rules and goals for the summary screen
    /// (#510): `full` is six complete pay cycles, `notYet` one expense yesterday and so no
    /// complete cycle. Moves the pay-cycle start day so today is 12 days in.
    @MainActor
    func seedAISummaryIfRequested() {
        #if DEBUG
        guard let state = UserDefaults.standard.string(forKey: "seedAISummary") else { return }
        let context = AppContainer.shared.mainContext
        try? context.delete(model: TransactionModel.self)
        try? context.delete(model: RecurrenceRule.self)
        try? context.delete(model: GoalModel.self)

        let calendar = Calendar.current
        let anchor = calendar.date(byAdding: .day, value: -12, to: .now)!
        let startDay = min(calendar.component(.day, from: anchor), 28)
        UserDefaults.standard.set(startDay, forKey: "payCycleStartDay")
        let cycleStart = PayCycleService.financialMonthStart(for: .now, startDay: startDay, calendar: calendar)

        guard state == "full" else {
            let yesterday = calendar.date(byAdding: .day, value: -1, to: .now)!
            context.insert(TransactionModel(timestamp: yesterday, amount: -20, note: "", category: "Groceries"))
            try? context.save()
            return
        }

        // Categories can survive a relaunch.
        for category in (try? context.fetch(FetchDescriptor<CategoryModel>())) ?? [] where category.name == "Mum's care" {
            context.delete(category)
        }
        let care = CategoryModel(name: "Mum's care", systemImage: "heart.fill", type: .expense)
        context.insert(care)
        let goal = GoalModel(
            name: "Divorce lawyer", targetAmount: 1500,
            deadline: calendar.date(byAdding: .month, value: 6, to: .now)!
        )
        context.insert(goal)

        func date(day: Int, cyclesAgo: Int) -> Date {
            let start = calendar.date(byAdding: .month, value: -cyclesAgo, to: cycleStart)!
            return calendar.date(byAdding: .hour, value: 10, to: calendar.date(byAdding: .day, value: day, to: start)!)!
        }
        func add(
            _ amount: Decimal, _ category: String, day: Int, cyclesAgo: Int, note: String = "",
            model: CategoryModel? = nil, currency: String = "EUR", goalId: UUID? = nil, ruleId: UUID? = nil
        ) {
            context.insert(TransactionModel(
                timestamp: date(day: day, cyclesAgo: cyclesAgo), amount: amount, note: note, category: category,
                categoryModel: model, currencyCode: currency, goalId: goalId, recurrenceRuleId: ruleId
            ))
        }

        // Both rules start at their last payment, so launch materialization only adds to the
        // current cycle, which the summary leaves out.
        let rentNote = "Bonifico Mario Rossi affitto"
        let rentPaid = date(day: 1, cyclesAgo: 1)
        let rent = RecurrenceRule(
            frequency: .monthly, interval: 1, startDate: rentPaid, lastMaterializedDate: rentPaid,
            amount: -800, note: rentNote, category: "Rent/Mortgage", currencyCode: "EUR"
        )
        context.insert(rent)
        let transferPaid = date(day: 3, cyclesAgo: 1)
        let transfer = RecurrenceRule(
            frequency: .monthly, interval: 1, startDate: transferPaid, lastMaterializedDate: transferPaid,
            amount: -50, note: "", category: "→ Divorce lawyer", currencyCode: "EUR", goalId: goal.id
        )
        context.insert(transfer)
        context.insert(RecurrenceRule(
            frequency: .yearly, interval: 1, startDate: calendar.date(byAdding: .month, value: 3, to: .now)!,
            autoRecord: false, amount: -480, note: "Car insurance", category: "Car Maintenance", currencyCode: "EUR"
        ))

        // Three restaurant payments a cycle, oldest first: 220 rising to 380.
        let restaurants: [[Decimal]] = [
            [60, 70, 90], [70, 80, 100], [80, 90, 110], [90, 110, 120], [100, 120, 130], [110, 130, 140],
        ]
        for (index, meals) in restaurants.enumerated() {
            let cyclesAgo = restaurants.count - index
            add(1850, "Salary", day: 0, cyclesAgo: cyclesAgo)
            add(-800, "Rent/Mortgage", day: 1, cyclesAgo: cyclesAgo, note: rentNote, ruleId: rent.id)
            add(-50, "→ Divorce lawyer", day: 3, cyclesAgo: cyclesAgo, goalId: goal.id, ruleId: transfer.id)
            add(-120, "Mum's care", day: 6, cyclesAgo: cyclesAgo, model: care)
            for day in [2, 7, 12, 17, 22] { add(-60, "Groceries", day: day, cyclesAgo: cyclesAgo) }
            for (day, amount) in zip([4, 11, 20], meals) {
                add(-amount, "Restaurants", day: day, cyclesAgo: cyclesAgo, note: "Dinner with Anna")
            }
            // $140, so the average reads €60 converted and €70 if it weren't.
            if cyclesAgo <= 3 { add(-140, "Shopping", day: 14, cyclesAgo: cyclesAgo, currency: "USD") }
        }
        add(600, "Bonus", day: 8, cyclesAgo: 3)
        add(-90, "Healthcare", day: 9, cyclesAgo: 3)
        try? context.save()
        #endif
    }

    /// `-resetTips` lets a Debug build re-see already-shown tips without an
    /// uninstall — the shared simulator is also used for manual testing that
    /// shouldn't get wiped by a reinstall (see feedback_shared_simulator_collision).
    func configureTips() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetTips") {
            try? Tips.resetDatastore()
            UserDefaults.standard.removeObject(forKey: "add_transaction_opened_once")
        }
        // Tip popovers land on top of whatever is being captured, so the screenshot
        // pass turns them off wholesale rather than dismissing them one by one.
        if ProcessInfo.processInfo.arguments.contains("-hideTips") {
            Tips.hideAllTipsForTesting()
        }
        #endif
        try? Tips.configure()
    }
}
