//
//  AISummaryNameChoices.swift
//  PersonalFinanceTraker
//

import Foundation

/// What the user hid, and which recurring notes they added, in the AI summary (#510).
struct AISummaryNameChoices: Codable, Equatable {
    var hidden: Set<String> = []          // AISummary.CustomName.id
    var shownNotes: Set<String> = []      // AISummary.RecurringNote.id
}

/// The remembered choices. UserDefaults like `DismissedRecurrencePatterns`: user choices, not ledger data.
enum AISummaryNameStore {
    private static let defaultsKey = "aiSummaryNameChoices"

    struct Saved: Codable {
        var choices: AISummaryNameChoices
        /// Every custom name id there was when saving: any other one is new.
        var knownNames: Set<String>
    }

    static func load(defaults: UserDefaults = .standard) -> Saved? {
        guard let data = defaults.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: data)
    }

    static func save(_ saved: Saved, defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(saved), forKey: defaultsKey)
    }

    static func removeAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }
}
