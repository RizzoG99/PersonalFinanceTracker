//
//  NotificationsOffAlert.swift
//  PersonalFinanceTraker
//

import SwiftUI

extension View {
    /// Explains that iOS Settings blocks the reminder and links there (#494). Shown wherever
    /// a permission request comes back denied, instead of silently resetting the control.
    func notificationsOffAlert(isPresented: Binding<Bool>) -> some View {
        alert("Notifications are off", isPresented: isPresented) {
            Button("Open Settings") { ReminderService.openSettings() }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Turn them on in iOS Settings to get your daily reminder.")
        }
    }
}
