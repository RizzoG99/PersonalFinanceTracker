//
//  SchemaMigrationTests.swift
//  PersonalFinanceTrakerTests
//

import CoreData
import Foundation
import SwiftData
import Testing
@testable import PersonalFinanceTraker

/// Copy of the model #191 removed from the app. SwiftData maps a model to its stored entity
/// by class name, so this recreates a store exactly as released builds left it.
@Model
final class DailyForecastCache {
    var monthKey: String
    var computedUpToDay: Int
    var days: [Int]
    var amounts: [Double]

    init(monthKey: String, computedUpToDay: Int, days: [Int], amounts: [Double]) {
        self.monthKey = monthKey
        self.computedUpToDay = computedUpToDay
        self.days = days
        self.amounts = amounts
    }
}

/// Proves that stores already on testers' devices still open, data intact, with the app's
/// real container setup. A store that fails to open means "reinstall", i.e. data loss.
struct SchemaMigrationTests {
    /// Writes a store with `oldSchema`, closes it, reopens it the way the app does, then runs `check`.
    /// `insert` adds whatever the old schema needs on top of the sample transaction.
    private func reopen(
        from oldSchema: Schema,
        insert: (ModelContext) -> Void = { _ in },
        check: (ModelContext) throws -> Void
    ) throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "store.sqlite")

        do {
            let configuration = ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)
            let context = ModelContext(try ModelContainer(for: oldSchema, configurations: configuration))
            context.insert(TransactionModel(timestamp: .now, amount: -42, note: "kept", category: "Groceries"))
            insert(context)
            try context.save()
        }

        // Twice: the first open may migrate the store, the second must accept what it left behind.
        for _ in 1...2 {
            let configuration = ModelConfiguration(schema: AppContainer.schema, url: url, cloudKitDatabase: .none)
            let context = ModelContext(try AppContainer.open(configuration))
            let transactions = try context.fetch(FetchDescriptor<TransactionModel>())
            #expect(transactions.map(\.note) == ["kept"])
            #expect(transactions.first?.amount == -42)
            try check(context)
        }
    }

    @Test("a store written before versioning opens with the migration plan, data intact")
    func unversionedStoreKeepsData() throws {
        try reopen(from: Schema(AppSchema.models)) { context in
            context.insert(MerchantCategoryMapping(merchant: "esselunga", categoryId: UUID()))
        } check: { context in
            let mappings = try context.fetchCount(FetchDescriptor<MerchantCategoryMapping>())
            #expect(mappings == 1)
        }
    }

    @Test("a store written with DailyForecastCache opens without it, data intact")
    func droppingForecastCacheKeepsData() throws {
        try reopen(from: Schema(AppSchema.models + [DailyForecastCache.self])) { context in
            context.insert(DailyForecastCache(monthKey: "2026-09", computedUpToDay: 3, days: [1, 2, 3], amounts: [1, 2, 3]))
        } check: { _ in }
    }

    /// SwiftData recognises a stored version by these hashes. If this fails, a `@Model` changed
    /// inside a released version: don't update the hashes, add a new version (see `SchemaV1`).
    @Test("the models of SchemaV1 haven't changed since release")
    func schemaV1IsFrozen() throws {
        let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: SchemaV1.models))
        let hashes = model.entityVersionHashesByName.mapValues { $0.base64EncodedString() }
        #expect(hashes == [
            "TransactionModel": "WRdRrClvbuF7Gjl320pCIlLni0+coCR54oPXxGJ/bXY=",
            "CategoryModel": "KtOJLMDum93BdRG9dc7eMHcY069BTBAwWsCa9cwMquU=",
            "CreditCardModel": "igaXAWyEUHy86+h7Yp1t+ZRoGZp/VMXFKAneo72MPPY=",
            "GoalModel": "jbE+AJKvh+kdEvv0yk1/a2lsnma5VcVVsCTbD2yWP6o=",
            "TravelModel": "joimHcpfRz7Nqoc2zd621KAzXkZG3CdmtwqIcsKmVn4=",
            "HealthScoreSnapshot": "f+oC4L111zXoBqswkAhAtavaru3zng8dwoal95ablq4=",
            "RecurrenceRule": "WNMdQ/rCABJNOXRXRD4nLP3JYYLCQC+p6JYDz7iUqI8=",
            "MerchantCategoryMapping": "ulqUHnPu0Pry5KRqS7atwlWGPcOS0w1jPUf4vgkDSi4=",
        ])
    }
}
