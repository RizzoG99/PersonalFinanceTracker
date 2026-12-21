//
//  ProfileReminderSection.swift
//  PersonalFinanceTraker
//

import SwiftUI

struct ProfileReminderSection: View {
    @AppStorage("reminderEnabled") private var reminderEnabled = false
    @AppStorage("reminderHour") private var reminderHour = 21
    @AppStorage("reminderMinute") private var reminderMinute = 0
    @State private var showingNotificationsOff = false

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(
                bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: .now
            ) ?? .now
        } set: { newValue in
            let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            reminderHour = comps.hour ?? 21
            reminderMinute = comps.minute ?? 0
            ReminderService.shared.reschedule(hasCompletedToday: false)
        }
    }

    /// nil = the time matches none of the anchors, i.e. the user picked their own.
    private var anchor: Binding<ReminderAnchor?> {
        Binding {
            ReminderAnchor(hour: reminderHour, minute: reminderMinute)
        } set: { newValue in
            guard let time = newValue?.time else { return }
            reminderHour = time.hour
            reminderMinute = time.minute
            ReminderService.shared.reschedule(hasCompletedToday: false)
        }
    }

    var body: some View {
        Toggle(isOn: $reminderEnabled) {
            Label("Daily Reminder", systemImage: "bell.badge")
        }
        .onChange(of: reminderEnabled) { _, enabled in
            if enabled {
                Task {
                    // The toggle stays on when iOS says no: switching it back silently left
                    // the user with no explanation. The row below says why and links to Settings.
                    if await ReminderService.shared.requestPermission() {
                        ReminderService.shared.reschedule(hasCompletedToday: false)
                    } else {
                        showingNotificationsOff = true
                    }
                }
            } else {
                ReminderService.shared.reschedule(hasCompletedToday: false)
            }
        }
        // On this row, not the last one: a Form recycles rows that are off screen, and an alert
        // on a recycled row never shows (the recap row is below the fold at large text sizes).
        .notificationsOffAlert(isPresented: $showingNotificationsOff)
        if reminderEnabled && ReminderService.shared.permission == .denied {
            // Stacked, not side by side: on iPhone the label and the button don't fit in one row.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "bell.slash").accessibilityHidden(true)
                    Text("Off in iOS Settings")
                }
                .foregroundStyle(.textMid)
                Button("Open Settings") { ReminderService.openSettings() }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        if reminderEnabled {
            Picker("When", selection: anchor) {
                ForEach(ReminderAnchor.allCases, id: \.self) { anchor in
                    Text(anchor.title).tag(Optional(anchor))
                }
                if anchor.wrappedValue == nil {
                    Text("Custom time").tag(ReminderAnchor?.none)
                }
            }
            DatePicker(
                "Time", selection: reminderTime, displayedComponents: .hourAndMinute
            )
        }
        Toggle(isOn: $recapEnabled) {
            Label("Monthly recap", systemImage: "calendar.badge.checkmark")
            Text("A notification on payday when last cycle's recap is ready")
        }
        .onChange(of: recapEnabled) { _, enabled in
            Task {
                if enabled, !(await ReminderService.shared.requestPermission()) {
                    recapEnabled = false
                }
                ReminderService.shared.scheduleMonthlyRecap()
            }
        }
    }

    /// On by default (#193); off removes the pending notification.
    @AppStorage("recapNotificationEnabled") private var recapEnabled = true
}
