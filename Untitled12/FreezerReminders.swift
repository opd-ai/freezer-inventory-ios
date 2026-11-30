//
//  FreezerReminders.swift
//  Untitled12
//
//  Local reminders: an optional nudge per dish, and an optional weekly
//  "Freezer check" that names the meals waiting longest. Everything is
//  scheduled on this device with the system's notification centre.
//

import Foundation
import SwiftUI
import UIKit
import UserNotifications

// MARK: - Settings

/// Both reminders start switched off, on this phone only.
struct ReminderSettings: Codable, Equatable {
    var weeklyCheckEnabled: Bool = false
    /// Calendar weekday numbers: 1 is Sunday, 7 is Saturday.
    var weekday: Int = 7
    var hour: Int = 9
    var minute: Int = 0
}

// MARK: - Scheduling

@MainActor
final class ReminderCenter: ObservableObject {
    static let shared = ReminderCenter()

    @Published private(set) var settings: ReminderSettings {
        didSet { save() }
    }

    /// The system's answer the last time we asked, so the settings screen can
    /// say plainly when notifications are switched off.
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private static let storageKey = "freezer.reminderSettings"
    private static let weeklyIdentifier = "weekly-freezer-check"
    private static let mealPrefix = "meal-"

    init() {
        if let data = UserDefaults.standard.data(forKey: ReminderCenter.storageKey),
           let saved = try? JSONDecoder().decode(ReminderSettings.self, from: data) {
            settings = saved
        } else {
            settings = ReminderSettings()
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: ReminderCenter.storageKey)
    }

    // MARK: - Permission

    var notificationsDenied: Bool { authorizationStatus == .denied }

    func refreshAuthorization() async {
        authorizationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Asks for permission the first time a reminder is switched on.
    private func ensureAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus

        switch status {
        case .authorized, .provisional, .ephemeral:
            authorizationStatus = status
            return true
        case .notDetermined:
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            let updated = await center.notificationSettings().authorizationStatus
            authorizationStatus = updated
            return updated == .authorized || updated == .provisional || updated == .ephemeral
        default:
            authorizationStatus = status
            return false
        }
    }

    static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Weekly check

    /// Switches the weekly check on or off. Returns false when the system won't
    /// allow notifications, so the screen can explain why.
    func setWeeklyCheck(_ enabled: Bool, items: [FreezerItem]) async -> Bool {
        guard enabled else {
            settings.weeklyCheckEnabled = false
            UNUserNotificationCenter.current()
                .removePendingNotificationRequests(withIdentifiers: [ReminderCenter.weeklyIdentifier])
            return true
        }

        guard await ensureAuthorization() else {
            settings.weeklyCheckEnabled = false
            return false
        }

        settings.weeklyCheckEnabled = true
        await scheduleWeekly(items: items)
        return true
    }

    func setWeeklyWeekday(_ weekday: Int, items: [FreezerItem]) async {
        settings.weekday = min(max(weekday, 1), 7)
        if settings.weeklyCheckEnabled {
            await scheduleWeekly(items: items)
        }
    }

    func setWeeklyTime(_ date: Date, items: [FreezerItem]) async {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        settings.hour = parts.hour ?? 9
        settings.minute = parts.minute ?? 0
        if settings.weeklyCheckEnabled {
            await scheduleWeekly(items: items)
        }
    }

    /// The chosen day and time as a date today, for the time picker.
    var weeklyTime: Date {
        var parts = DateComponents()
        parts.hour = settings.hour
        parts.minute = settings.minute
        return Calendar.current.date(from: parts) ?? Date()
    }

    func weekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        guard !symbols.isEmpty else { return "Saturday" }
        let index = min(max(weekday - 1, 0), symbols.count - 1)
        return symbols[index]
    }

    private func scheduleWeekly(items: [FreezerItem]) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [ReminderCenter.weeklyIdentifier])
        guard settings.weeklyCheckEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "Freezer check"
        content.body = weeklyBody(oldest: items)
        content.sound = .default
        content.threadIdentifier = "freezer-check"

        var parts = DateComponents()
        parts.weekday = settings.weekday
        parts.hour = settings.hour
        parts.minute = settings.minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
        let request = UNNotificationRequest(
            identifier: ReminderCenter.weeklyIdentifier,
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }

    // MARK: - Meal nudges

    /// Schedules the nudge for one dish, asking for permission first.
    func setMealReminder(for item: FreezerItem, at date: Date) async -> Bool {
        guard date > Date() else { return false }
        guard await ensureAuthorization() else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Use next: \(item.displayName)"
        content.body = mealBody(item)
        content.sound = .default
        content.threadIdentifier = "freezer-meal"

        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        let request = UNNotificationRequest(
            identifier: mealIdentifier(for: item.id),
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(request)
        return true
    }

    func cancelMealReminder(for id: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [mealIdentifier(for: id)])
    }

    /// Keeps the notifications true to the inventory: a weekly check naming the
    /// dishes waiting longest, and no nudge left behind for a dish that has gone.
    func reconcile(items: [FreezerItem]) async {
        await refreshAuthorization()

        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let live = Set(items.filter { $0.reminderDate != nil }.map { mealIdentifier(for: $0.id) })
        let stale = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(ReminderCenter.mealPrefix) && !live.contains($0) }

        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }

        if settings.weeklyCheckEnabled {
            await scheduleWeekly(items: items)
        }
    }

    private func mealIdentifier(for id: UUID) -> String {
        ReminderCenter.mealPrefix + id.uuidString
    }

    // MARK: - Wording

    private func daysFrozen(_ item: FreezerItem) -> Int {
        max(0, Calendar.current.dateComponents([.day], from: item.dateFrozen, to: Date()).day ?? 0)
    }

    private func mealBody(_ item: FreezerItem) -> String {
        let days = daysFrozen(item)
        let age = days == 0 ? "frozen today" : days == 1 ? "frozen 1 day ago" : "frozen \(days) days ago"
        let portions = item.portions == 1 ? "1 portion" : "\(item.portions) portions"
        return "\(age) · \(portions) in \(item.location). Reach for this one next."
    }

    private func weeklyBody(oldest: [FreezerItem]) -> String {
        let next = Array(oldest.prefix(3))
        guard !next.isEmpty else {
            return "Your freezer is empty — nothing waiting to be eaten. Log what you freeze next."
        }

        let names = next.map { item -> String in
            let days = daysFrozen(item)
            let age = days == 0 ? "today" : days == 1 ? "1 day" : "\(days) days"
            return "\(item.displayName) (\(age))"
        }

        let list = ListFormatter.localizedString(byJoining: names)
        let rest = oldest.count - next.count
        let more = rest > 0 ? " Plus \(rest) more in the freezer." : ""
        return "Waiting longest: \(list).\(more)"
    }
}

// MARK: - Permission alert

extension View {
    /// A plain explanation when the system has notifications switched off.
    @MainActor
    func reminderPermissionAlert(isPresented: Binding<Bool>) -> some View {
        alert("Notifications are off", isPresented: isPresented) {
            Button("Open Settings") { ReminderCenter.openSystemSettings() }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Freezer can only nudge you if notifications are allowed. Turn them on in Settings, then switch the reminder on again.")
        }
    }
}
