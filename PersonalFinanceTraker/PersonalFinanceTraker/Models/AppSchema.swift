//
//  AppSchema.swift
//  PersonalFinanceTraker
//

import SwiftData

/// The schema of the first App Store release.
///
/// Every change to a stored `@Model` property goes in a new version:
/// 1. Copy the models as they are now into this enum, so it keeps describing the old store.
/// 2. Add `SchemaV2` listing the live models, and point `AppSchema` at it.
/// 3. Append `SchemaV2` and a `MigrationStage` to `AppMigrationPlan`.
/// 4. Add an on-disk test for the transition in `SchemaMigrationTests`.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            TransactionModel.self,
            CategoryModel.self,
            CreditCardModel.self,
            GoalModel.self,
            TravelModel.self,
            HealthScoreSnapshot.self,
            RecurrenceRule.self,
            MerchantCategoryMapping.self,
        ]
    }
}

/// The version the app reads and writes today.
typealias AppSchema = SchemaV1

enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
