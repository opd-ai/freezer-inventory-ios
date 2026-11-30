//
//  ReminderSettingsView.swift
//  Untitled12
//
//  The small settings section for reminders: the weekly "Freezer check",
//  the meal nudges that are switched on, and what the app does not promise.
//

import SwiftUI

struct ReminderSettingsView: View {
    let store: FreezerStore

    @ObservedObject private var reminders = ReminderCenter.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showPermissionAlert = false
    @State private var pulse = 0

    private var mealsWithReminders: [FreezerItem] {
        store.useNextOrder.filter { $0.reminderDate != nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                weeklySection
                mealsSection
                noteSection
            }
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .reminderPermissionAlert(isPresented: $showPermissionAlert)
            .sensoryFeedback(.success, trigger: pulse)
            .task { await reminders.refreshAuthorization() }
        }
        .tint(.teal)
    }

    // MARK: - Weekly check

    private var weeklySection: some View {
        Section {
            Toggle(isOn: weeklyBinding) {
                Label("Freezer check", systemImage: "bell.badge")
            }
            .tint(.teal)

            if reminders.settings.weeklyCheckEnabled {
                Picker("Day", selection: weekdayBinding) {
                    ForEach(1...7, id: \.self) { day in
                        Text(reminders.weekdayName(day)).tag(day)
                    }
                }
                DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
            }

            if reminders.notificationsDenied {
                Button {
                    ReminderCenter.openSystemSettings()
                } label: {
                    Label("Notifications are off — open Settings", systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                }
                .foregroundStyle(.secondary)
            }
        } header: {
            Text("Weekly check")
        } footer: {
            Text(weeklyFooter)
        }
    }

    private var weeklyFooter: String {
        guard reminders.settings.weeklyCheckEnabled else {
            return "One nudge a week naming the meals waiting longest. Off until you switch it on."
        }
        let day = reminders.weekdayName(reminders.settings.weekday)
        let time = reminders.weeklyTime.formatted(date: .omitted, time: .shortened)
        return "Every \(day) at \(time), a nudge that lists the meals waiting longest in your freezer."
    }

    private var weeklyBinding: Binding<Bool> {
        Binding(
            get: { reminders.settings.weeklyCheckEnabled },
            set: { isOn in
                Task { @MainActor in
                    let allowed = await reminders.setWeeklyCheck(isOn, items: store.useNextOrder)
                    if !allowed { showPermissionAlert = true }
                    pulse += 1
                }
            }
        )
    }

    private var weekdayBinding: Binding<Int> {
        Binding(
            get: { reminders.settings.weekday },
            set: { day in
                Task { @MainActor in
                    await reminders.setWeeklyWeekday(day, items: store.useNextOrder)
                }
            }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { reminders.weeklyTime },
            set: { date in
                Task { @MainActor in
                    await reminders.setWeeklyTime(date, items: store.useNextOrder)
                }
            }
        )
    }

    // MARK: - Meal reminders

    private var mealsSection: some View {
        Section {
            if mealsWithReminders.isEmpty {
                Text("No meal reminders yet. Open a dish and switch on “Remind me”.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(mealsWithReminders) { item in
                    mealRow(item)
                }
            }
        } header: {
            Text("Meal reminders")
        } footer: {
            Text("Each dish can carry its own nudge — handy for the one you keep meaning to eat.")
        }
    }

    private func mealRow(_ item: FreezerItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.subheadline.weight(.semibold))
                Text(reminderLine(item))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button {
                store.setReminder(nil, for: item)
                ReminderCenter.shared.cancelMealReminder(for: item.id)
                pulse += 1
            } label: {
                Image(systemName: "bell.slash")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Turn off the reminder for \(item.displayName)")
        }
        .padding(.vertical, 2)
    }

    private func reminderLine(_ item: FreezerItem) -> String {
        guard let date = item.reminderDate else { return "" }
        return "Reminder \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    // MARK: - Note

    private var noteSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Dates and reminders, not advice", systemImage: "info.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.teal)
                Text("Freezer remembers when you froze something and can nudge you to use it. It doesn't judge whether food is still safe to eat — check your freezer's guidance and use your own judgement.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Reminders are scheduled on this device only. Nothing is sent anywhere.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }
}

#Preview {
    ReminderSettingsView(store: FreezerStore())
}
