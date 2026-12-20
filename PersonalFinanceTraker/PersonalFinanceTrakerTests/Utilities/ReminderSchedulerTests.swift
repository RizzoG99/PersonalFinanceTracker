//
//  ReminderSchedulerTests.swift
//  PersonalFinanceTrakerTests
//

import Foundation
import Testing
@testable import PersonalFinanceTraker

struct ReminderSchedulerTests {

    // Fixed "now": 2026-07-23 10:00 local
    private var now: Date {
        Calendar.current.date(
            from: DateComponents(year: 2026, month: 7, day: 23, hour: 10, minute: 0)
        )!
    }

    @Test func schedulesFourteenDaysWhenReminderTimeIsAhead() {
        let dates = ReminderScheduler.fireDates(
            now: now, hour: 21, minute: 0, hasCompletedToday: false
        )
        #expect(dates.count == 14)
        let first = Calendar.current.dateComponents([.day, .hour], from: dates[0])
        #expect(first.day == 23)
        #expect(first.hour == 21)
    }

    @Test func skipsTodayWhenAlreadyLogged() {
        let dates = ReminderScheduler.fireDates(
            now: now, hour: 21, minute: 0, hasCompletedToday: true
        )
        #expect(dates.count == 13)
        #expect(Calendar.current.component(.day, from: dates[0]) == 24)
    }

    @Test func skipsTodayWhenTimeHasPassed() {
        let dates = ReminderScheduler.fireDates(
            now: now, hour: 9, minute: 0, hasCompletedToday: false
        )
        #expect(dates.count == 13)
        #expect(Calendar.current.component(.day, from: dates[0]) == 24)
    }

    // S5 (#494): normal wording for the first two days, softer from the third, then silence.
    @Test func wordingSoftensFromTheThirdDayAndStopsAfterTheFourteenth() {
        let reminders = ReminderScheduler.reminders(now: now, hour: 21, minute: 0, hasCompletedToday: false)
        #expect(reminders.map(\.offset) == Array(0..<14))
        #expect(reminders.prefix(2).allSatisfy { $0.tone == .normal })
        #expect(reminders.dropFirst(2).allSatisfy { $0.tone == .soft })
        let lastDay = Calendar.current.component(.day, from: reminders.last!.date)
        #expect(lastDay == 23 + 13 - 31)  // 5 August: nothing beyond the fourteenth day
    }

    // The tone follows the day offset, not the position: with today skipped the first request
    // is tomorrow (offset 1, still normal) and the softening starts at the same calendar day.
    @Test func toneFollowsTheDayOffsetWhenTodayIsSkipped() {
        let reminders = ReminderScheduler.reminders(now: now, hour: 21, minute: 0, hasCompletedToday: true)
        #expect(reminders.first?.offset == 1)
        #expect(reminders.first?.tone == .normal)
        #expect(reminders[1].tone == .soft)
    }

    @Test func dstChangeKeepsTheLocalReminderTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Rome"))
        // 2026-03-28 10:00; clocks go forward on the night of the 29th.
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 10))!
        let reminders = ReminderScheduler.reminders(
            now: start, hour: 21, minute: 0, hasCompletedToday: false, calendar: calendar
        )
        #expect(reminders.count == 14)
        #expect(reminders.allSatisfy { calendar.component(.hour, from: $0.date) == 21 })
    }

    // S4 (#494): only today's request goes. Ids are numbered by position in older builds, so the
    // match is on the trigger date; other notifications are never touched.
    @Test func cancelsOnlyTodaysReminderByTriggerDate() {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        let pending: [(id: String, fire: Date?)] = [
            ("daily-log-reminder-0", tomorrow),  // today was skipped, so "-0" is tomorrow
            ("daily-log-reminder-1", now),
            ("daily-log-reminder-2", nil),
            ("monthly-recap", now),
        ]
        #expect(ReminderScheduler.reminderIDs(firingOn: now, among: pending) == ["daily-log-reminder-1"])
    }

    @Test func permissionStateMapsEveryIOSStatus() {
        #expect(ReminderPermissionState(.notDetermined) == .notDetermined)
        #expect(ReminderPermissionState(.denied) == .denied)
        #expect(ReminderPermissionState(.authorized) == .allowed)
        #expect(ReminderPermissionState(.provisional) == .allowed)
        #expect(ReminderPermissionState(.ephemeral) == .allowed)
    }

    @Test func anchorsSetTheirTimeAndYieldToACustomOne() {
        for anchor in ReminderAnchor.allCases {
            #expect(ReminderAnchor(hour: anchor.time.hour, minute: anchor.time.minute) == anchor)
        }
        #expect(ReminderAnchor(hour: 21, minute: 30) == nil)
    }

    // The reminder copy is resolved in the device's language, so asserting the English wording
    // directly only held on an English simulator — on an Italian one the same correct code returned
    // "Registra le spese di oggi" and the test failed. Split into the two things actually worth
    // protecting: that the service still points at these catalogue keys, and that both languages
    // have real copy behind them.

    @Test func reminderCopyUsesTheCatalogueKeys() {
        let normal = ReminderService.copy(for: .normal)
        #expect(normal.title == String(localized: "Log today's spending"))
        #expect(normal.body == String(localized: "A quick check-in takes 30 seconds."))
        let soft = ReminderService.copy(for: .soft)
        #expect(soft.title == String(localized: "Whenever you're ready"))
        #expect(soft.body == String(localized: "Log today's spending or mark it as a no-spend day. No pressure."))
    }

    @Test func reminderCopyIsTranslatedInEveryShippedLanguage() throws {
        let expected = [
            "en": ("Log today's spending", "A quick check-in takes 30 seconds."),
            "it": ("Registra le spese di oggi", "Un controllo veloce richiede 30 secondi."),
        ]
        for (language, copy) in expected {
            // The language bundle, not String(localized:locale:) — that initializer's locale only
            // affects how interpolations are formatted, not which table is consulted, so it returned
            // the simulator's language for both entries.
            let bundle = try #require(
                Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)),
                "no \(language).lproj in the app bundle"
            )
            #expect(bundle.localizedString(forKey: "Log today's spending", value: nil, table: nil) == copy.0)
            #expect(bundle.localizedString(
                forKey: "A quick check-in takes 30 seconds.", value: nil, table: nil) == copy.1)
        }
    }
}
