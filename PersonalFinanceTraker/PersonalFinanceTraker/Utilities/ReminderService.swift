//
//  ReminderService.swift
//  PersonalFinanceTraker
//

import Foundation
import SwiftUI
import UIKit
import UserNotifications

/// The iOS notification permission as the reminder cares about it (#494). `provisional` and
/// `ephemeral` deliver, so they count as allowed.
enum ReminderPermissionState: Equatable, Sendable {
    case notDetermined, allowed, denied

    init(_ status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        default: self = .allowed
        }
    }
}

/// A moment of the day the reminder hangs on ("after dinner") instead of a bare clock time
/// (#494): a habit tied to a cue sticks better than one tied to a number. Only a shortcut to
/// the time — the time picker stays and always wins, and nothing but hour and minute is stored.
enum ReminderAnchor: CaseIterable, Equatable {
    case morning, afterWork, afterDinner

    var time: (hour: Int, minute: Int) {
        switch self {
        case .morning: (8, 0)
        case .afterWork: (18, 0)
        case .afterDinner: (21, 0)
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .morning: "In the morning"
        case .afterWork: "After work"
        case .afterDinner: "After dinner"
        }
    }

    /// The anchor whose time is exactly this one; nil once the user picks their own time.
    init?(hour: Int, minute: Int) {
        guard let match = Self.allCases.first(where: { $0.time == (hour, minute) }) else { return nil }
        self = match
    }
}

/// Pure scheduling decisions, separated from UNUserNotificationCenter for tests.
struct ReminderScheduler {
    /// How many days ahead are scheduled. A user who stops opening the app gets this many
    /// reminders, then silence (#494) — there is no background refresh to extend it.
    static let horizonDays = 14
    /// From the third day without opening the app on, the wording softens.
    static let softFromOffset = 2

    enum Tone: Equatable { case normal, soft }

    struct Reminder: Equatable {
        /// Days from `now`; 0 is today.
        let offset: Int
        let date: Date
        var tone: Tone { offset >= ReminderScheduler.softFromOffset ? .soft : .normal }
    }

    /// The next `horizonDays` daily reminders at hour:minute. Today is skipped when the user
    /// already completed their check-in or the time has already passed.
    static func reminders(
        now: Date,
        hour: Int,
        minute: Int,
        hasCompletedToday: Bool,
        calendar: Calendar = .current
    ) -> [Reminder] {
        (0..<horizonDays).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let fire = calendar.date(
                    bySettingHour: hour, minute: minute, second: 0, of: day
                  )
            else { return nil }
            if offset == 0 && (hasCompletedToday || fire <= now) { return nil }
            return Reminder(offset: offset, date: fire)
        }
    }

    static func fireDates(
        now: Date,
        hour: Int,
        minute: Int,
        hasCompletedToday: Bool,
        calendar: Calendar = .current
    ) -> [Date] {
        reminders(now: now, hour: hour, minute: minute, hasCompletedToday: hasCompletedToday, calendar: calendar)
            .map(\.date)
    }

    /// Ids of the daily reminders that fire on `now`'s day. Matches on the trigger date, not on
    /// the id's number: requests scheduled before #494 were numbered by position, so "-0" was
    /// not always today.
    static func reminderIDs(
        firingOn now: Date,
        among pending: [(id: String, fire: Date?)],
        calendar: Calendar = .current
    ) -> [String] {
        pending.compactMap { request in
            guard request.id.hasPrefix(ReminderService.idPrefix),
                  let fire = request.fire,
                  calendar.isDate(fire, inSameDayAs: now) else { return nil }
            return request.id
        }
    }

    /// The monthly recap notification (#193): 09:00 on the next payday, named after the cycle
    /// that closes then — the same name the recap card will show.
    static func recapFire(
        now: Date,
        payCycleStartDay: Int,
        calendar: Calendar = .current
    ) -> (date: Date, cycleName: String)? {
        let start = PayCycleService.financialMonthStart(for: now, startDay: payCycleStartDay, calendar: calendar)
        guard let payday = calendar.date(byAdding: .month, value: 1, to: start),
              let fire = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: payday) else { return nil }
        return (fire, MonthlyRecap.cycleName(start: start, end: payday, calendar: calendar))
    }
}

@MainActor
@Observable
final class ReminderService {
    static let shared = ReminderService()
    /// The system permission alert is up. It deactivates the scene like the app switcher does,
    /// so the lock overlay would swap the privacy cover in behind it — read by
    /// `LockOverlayDecision` the same way as our Face ID prompt.
    private(set) var isPermissionPromptInFlight = false
    // nonisolated: an immutable constant read from the notification delegate
    // (a nonisolated context) as well as on the main actor.
    nonisolated static let idPrefix = "daily-log-reminder-"
    /// No streak-loss framing (#494): broken visible streaks make people disengage. From the
    /// third day without opening the app the wording gets softer still. Neither shows an amount.
    nonisolated static func copy(for tone: ReminderScheduler.Tone) -> (title: String, body: String) {
        switch tone {
        case .normal:
            (String(localized: "Log today's spending"), String(localized: "A quick check-in takes 30 seconds."))
        case .soft:
            (String(localized: "Whenever you're ready"),
             String(localized: "Log today's spending or mark it as a no-spend day. No pressure."))
        }
    }
    @ObservationIgnored private let center = UNUserNotificationCenter.current()

    /// The real iOS permission, refreshed by `refreshPermission()` (scene `.active`, and after
    /// every request). Not persisted: iOS owns it and the user can change it any time.
    private(set) var permission: ReminderPermissionState = .notDetermined

    func refreshPermission() async {
        #if DEBUG
        if let fake = Self.fakePermission { permission = fake; return }
        #endif
        permission = ReminderPermissionState(await center.notificationSettings().authorizationStatus)
    }

    #if DEBUG
    /// `-fakeNotificationPermission denied|allowed` lets scenario tests drive the permission
    /// states: the simulator's real permission can't be set from XCUITest and its system alert
    /// can't be dismissed deterministically.
    private static var fakePermission: ReminderPermissionState? {
        switch UserDefaults.standard.string(forKey: "fakeNotificationPermission") {
        case "denied": .denied
        case "allowed": .allowed
        default: nil
        }
    }
    #endif

    /// True when the user allows notifications. Never prompts when the answer is already
    /// denied: iOS shows its alert once, so a denied user must go to Settings (`openSettings`).
    func requestPermission() async -> Bool {
        #if DEBUG
        if let fake = Self.fakePermission { permission = fake; return fake == .allowed }
        #endif
        // Only when the alert will really show: a flag left up with no alert would leave the
        // task-switcher snapshot uncovered.
        isPermissionPromptInFlight = await center.notificationSettings().authorizationStatus == .notDetermined
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        // Like Face ID: the scene is still inactive when the answer arrives and turns active a
        // moment later; clearing now would flash the cover in that gap. AuthenticationWrapper
        // ends it on `.active`/`.background`; if we're already active, end it here.
        if UIApplication.shared.applicationState == .active { isPermissionPromptInFlight = false }
        await refreshPermission()
        return granted
    }

    /// The app's page in iOS Settings, where a denied permission is turned back on.
    static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    /// Called by AuthenticationWrapper when the scene is active again or truly backgrounded.
    func endPermissionPrompt() {
        isPermissionPromptInFlight = false
    }

    /// ponytail: `horizonDays` one-shot requests, rescheduled on scene-phase changes — no
    /// background task. If the app isn't opened for two weeks, reminders stop until next
    /// launch; add BGAppRefresh if that ever matters.
    func reschedule(hasCompletedToday: Bool) {
        // Covers the 7-day ids of earlier builds too: the new range is a superset.
        center.removePendingNotificationRequests(
            withIdentifiers: (0..<ReminderScheduler.horizonDays).map { "\(Self.idPrefix)\($0)" }
        )
        guard UserDefaults.standard.bool(forKey: "reminderEnabled") else { return }
        let hour = UserDefaults.standard.object(forKey: "reminderHour") as? Int ?? 21
        let minute = UserDefaults.standard.object(forKey: "reminderMinute") as? Int ?? 0

        let reminders = ReminderScheduler.reminders(
            now: .now, hour: hour, minute: minute, hasCompletedToday: hasCompletedToday
        )
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            let copy = Self.copy(for: reminder.tone)
            content.title = copy.title
            content.body = copy.body
            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: reminder.date
            )
            center.add(UNNotificationRequest(
                identifier: "\(Self.idPrefix)\(reminder.offset)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            ))
        }
    }

    /// Today's reminder is pointless once something was logged outside the app (an App Intent).
    /// Tomorrow's stays. Nonisolated: App Intents run off the main actor.
    nonisolated static func cancelTodayReminder(now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map {
            (id: $0.identifier, fire: ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate())
        }
        center.removePendingNotificationRequests(
            withIdentifiers: ReminderScheduler.reminderIDs(firingOn: now, among: pending)
        )
    }

    nonisolated static let recapId = "monthly-recap"

    /// One request at the next payday, replaced on every call (by its own id only, so it and
    /// the daily reminder never remove each other). On unless turned off in Settings.
    /// `cycleHasActivity: false` skips it — "your recap is ready" for a card that won't show.
    /// ponytail: like the daily reminder, only rescheduled while the app runs.
    func scheduleMonthlyRecap(cycleHasActivity: Bool = true) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.recapId])
        let enabled = UserDefaults.standard.object(forKey: "recapNotificationEnabled") as? Bool ?? true
        guard enabled, cycleHasActivity,
              let fire = ReminderScheduler.recapFire(now: .now, payCycleStartDay: AppSettings.storedStartDay)
        else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your \(fire.cycleName) recap is ready")
        content.body = String(localized: "See what changed compared to the cycle before.")
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire.date)
        center.add(UNNotificationRequest(
            identifier: Self.recapId,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        ))
    }
}
