//
//  AddTransactionIntent.swift
//  PersonalFinanceTraker
//

import AppIntents
import Foundation
import UIKit

enum QuickAddType: String, AppEnum {
    case expense, income

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Type"
    static let caseDisplayRepresentations: [QuickAddType: DisplayRepresentation] = [
        .expense: "Expense",
        .income: "Income",
    ]
}

struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Category"
    static let defaultQuery = CategoryEntityQuery()

    let id: String  // category name

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id.removingLeadingEmoji.localizedCategoryDisplay)")
    }
}

struct CategoryEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CategoryEntity] {
        identifiers.map { CategoryEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [CategoryEntity] {
        let repo = TransactionActor.make(AppContainer.shared)
        return try await repo.fetchCategories().map { CategoryEntity(id: $0.name) }
    }
}

struct AddTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Transaction"
    static let description = IntentDescription(
        "Quickly log an expense or income without opening the app."
    )

    @Parameter(title: "Amount", requestValueDialog: "How much?")
    var amount: Double

    @Parameter(title: "Category", requestValueDialog: "Which category?")
    var category: CategoryEntity

    @Parameter(title: "Type", requestValueDialog: "Is this an expense or income?")
    var type: QuickAddType

    @Parameter(title: "Note")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$type) of \(\.$amount) in \(\.$category)") {
            \.$note
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Fail gracefully if the device is locked and the store is protected.
        // When `.complete` protection is active, the store is inaccessible until unlock.
        guard await UIApplication.shared.isProtectedDataAvailable else {
            return .result(dialog: "Unlock your phone to add a transaction.")
        }

        let repo = TransactionActor.make(AppContainer.shared)
        let categories = try await repo.fetchCategories()
        let input = try QuickAddService.makeInput(
            amount: amount,
            categoryName: category.id,
            isExpense: type == .expense,
            note: note ?? "",
            categories: categories
        )
        try await repo.add(input)
        await HabitSnapshotUpdater.refresh(using: repo)
        await ReminderService.cancelTodayReminder()
        // Category only, like the Repeat intent: Siri speaks the dialog aloud, and the amount
        // here was also hard-coded to EUR (#494).
        return .result(dialog: "Added \(input.category.removingLeadingEmoji.localizedCategoryDisplay).")
    }
}

struct RepeatTransactionTemplateIntent: AppIntent {
    static let title: LocalizedStringResource = "Repeat Transaction"
    static let description = IntentDescription(
        "Repeat a recent transaction template without opening the app."
    )

    @Parameter(title: "Amount")
    var amount: Double

    @Parameter(title: "Category")
    var category: String

    @Parameter(title: "Type")
    var type: QuickAddType

    @Parameter(title: "Note")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Repeat \(\.$category)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard await UIApplication.shared.isProtectedDataAvailable else {
            return .result(dialog: "Unlock your phone to add a transaction.")
        }

        let repo = TransactionActor.make(AppContainer.shared)
        let categories = try await repo.fetchCategories()
        let input = try QuickAddService.makeInput(
            amount: amount,
            categoryName: category,
            isExpense: type == .expense,
            note: note ?? "",
            categories: categories
        )
        try await repo.add(input)
        await HabitSnapshotUpdater.refresh(using: repo)
        await ReminderService.cancelTodayReminder()
        return .result(dialog: "Added \(input.category.removingLeadingEmoji.localizedCategoryDisplay).")
    }
}

enum HabitSnapshotUpdater {
    static func refresh(using repo: any ITransactionRepository) async {
        let measurement = PerformanceAuditRecorder.begin("Habit.refresh")
        guard let transactions = try? await repo.fetchAll() else {
            PerformanceAuditRecorder.end(measurement, outcome: .failed)
            return
        }
        let now = Date.now
        let status = HabitLoggingService.computeStatus(transactions: transactions, now: now)
        if status.hasLoggedToday {
            DailyCheckInStore.undoNoSpend(for: now)
        }
        let checkInStatus = DailyCheckInService.computeStatus(
            transactions: transactions,
            noSpendDateKeys: DailyCheckInStore.noSpendDateKeys(),
            now: now
        )
        let templates = HabitLoggingService.quickTemplates(from: transactions)
        HabitWidgetSnapshotStore.save(HabitWidgetSnapshotStore.makeSnapshot(
            status: status,
            checkInStatus: checkInStatus,
            templates: templates,
            now: now
        ))
        PerformanceAuditRecorder.end(measurement, metadata: "transactions=\(transactions.count)")
    }
}

struct PFTShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTransactionIntent(),
            phrases: [
                "Add a transaction in \(.applicationName)",
                "Log an expense in \(.applicationName)",
                "Aggiungi una transazione con \(.applicationName)",
                "Registra una spesa con \(.applicationName)",
            ],
            shortTitle: "Add Transaction",
            systemImageName: "plus.circle.fill"
        )
    }
}
