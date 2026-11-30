//
//  ItemDetailView.swift
//  Untitled12
//

import SwiftUI
import PhotosUI

struct ItemDetailView: View {
    @ObservedObject var store: FreezerStore
    @Environment(\.dismiss) private var dismiss

    let item: FreezerItem

    @State private var name: String = ""
    @State private var note: String = ""
    @State private var dateFrozen = Date()
    @State private var portions = 1
    @State private var location = "Top drawer"
    @State private var showNewLocation = false
    @State private var newLocation = ""
    @State private var confirmDelete = false
    @State private var showingRestock = false
    @State private var labelRequest: LabelRequest?
    @State private var reminderDate: Date?
    @State private var showReminderPermission = false
    @State private var actionPulse = 0
    @State private var loaded = false
    @State private var showingPhotoOptions = false
    @State private var showingPhotoPicker = false
    @State private var showingCamera = false
    @State private var photoPickerItem: PhotosPickerItem?

    /// Live copy from the store so take/restock actions reflect immediately.
    private var current: FreezerItem {
        store.item(with: item.id) ?? item
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    photoBlock
                        .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
                }

                Section {
                    takePortionButton
                    takeAllButton
                    restockButton
                } header: {
                    Text("What happened?")
                } footer: {
                    Text("When portions run out, the dish leaves the inventory automatically.")
                }

                Section("Meal") {
                    TextField("Meal name", text: $name)
                        .font(.headline)
                    TextField("Note (optional)", text: $note, axis: .vertical)
                        .font(.subheadline)
                        .lineLimit(1...3)
                    Picker("Freezer spot", selection: $location) {
                        ForEach(store.locations, id: \.self) { loc in
                            Text(loc).tag(loc)
                        }
                        Text("New location…").tag("__new__")
                    }
                    .onChange(of: location) { _, newValue in
                        if newValue == "__new__" {
                            showNewLocation = true
                            location = item.location
                        }
                    }
                }

                Section("When & how much") {
                    DatePicker("Date frozen", selection: $dateFrozen, displayedComponents: .date)
                    Stepper(value: $portions, in: 1...99) {
                        Text("Portions: \(portions)")
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "snowflake")
                            .foregroundStyle(.teal)
                        Text(timeInFreezerText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Toggle(isOn: reminderBinding) {
                        Label("Remind me", systemImage: "bell")
                    }
                    .tint(.teal)

                    if reminderDate != nil {
                        DatePicker(
                            "When",
                            selection: reminderDateBinding,
                            in: Date()...,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }
                } header: {
                    Text("Reminder")
                } footer: {
                    Text(reminderFooter)
                }

                Section {
                    Button {
                        labelRequest = LabelRequest(items: [labelItem])
                    } label: {
                        Label("Make a freezer label", systemImage: "tag")
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(.teal)
                } footer: {
                    Text("A printable card with the meal, date, portions and drawer — share it or print it.")
                }

                if !current.activityTrail.isEmpty {
                    Section("Activity") {
                        ForEach(current.activityTrail) { event in
                            HStack {
                                Label {
                                    Text(event.text)
                                        .font(.subheadline)
                                } icon: {
                                    Image(systemName: icon(for: event.kind))
                                        .foregroundStyle(.teal)
                                        .font(.footnote)
                                }
                                Spacer()
                                Text(relativeDate(event.date))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Remove from freezer", systemImage: "trash")
                    }
                }
            }
            .reminderPermissionAlert(isPresented: $showReminderPermission)
            .navigationTitle(current.name.isEmpty ? "Unnamed dish" : current.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        saveEdits()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                "Remove “\(current.name.isEmpty ? "Unnamed dish" : current.name)” from the inventory?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Remove dish", role: .destructive) {
                    ReminderCenter.shared.cancelMealReminder(for: item.id)
                    store.delete(item)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("It will be deleted from your freezer inventory.")
            }
            .alert("New location", isPresented: $showNewLocation) {
                TextField("e.g. Garage chest", text: $newLocation)
                Button("Save") {
                    let trimmed = newLocation.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        store.addLocation(trimmed)
                        location = trimmed
                    }
                    newLocation = ""
                }
                Button("Cancel", role: .cancel) { newLocation = "" }
            } message: {
                Text("Name the drawer, shelf or chest.")
            }
            .sheet(isPresented: $showingRestock) {
                RestockSheet(item: current) { added, refreeze in
                    store.restock(item, portions: added, refreezeToday: refreeze)
                    if let updated = store.item(with: item.id) {
                        portions = updated.portions
                        dateFrozen = updated.dateFrozen
                    }
                    actionPulse += 1
                }
                .presentationDetents([.medium])
            }
            .sheet(item: $labelRequest) { request in
                LabelSheetView(items: request.items)
            }
            .confirmationDialog("Dish photo", isPresented: $showingPhotoOptions, titleVisibility: .visible) {
                if DishCameraPicker.isCameraAvailable {
                    Button("Take a photo") { showingCamera = true }
                }
                Button(current.photoFileName == nil ? "Choose from library" : "Choose another photo") {
                    showingPhotoPicker = true
                }
                if current.photoFileName != nil {
                    Button("Remove photo", role: .destructive) { removePhoto() }
                }
                Button("Cancel", role: .cancel) {}
            }
            .photosPicker(isPresented: $showingPhotoPicker, selection: $photoPickerItem, matching: .images)
            .onChange(of: photoPickerItem) { _, picked in
                guard let picked else { return }
                Task { @MainActor in
                    if let data = try? await picked.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        applyPhoto(image)
                    }
                    photoPickerItem = nil
                }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                DishCameraPicker(
                    onCapture: { image in applyPhoto(image) },
                    onFinish: { showingCamera = false }
                )
                .ignoresSafeArea()
            }
            .sensoryFeedback(.success, trigger: actionPulse)
            .onAppear(perform: load)
        }
        .tint(.teal)
    }

    // MARK: - Photo

    /// The picture at the top of the screen, and the way to add, replace or
    /// remove it.
    private var photoBlock: some View {
        Button {
            showingPhotoOptions = true
        } label: {
            photoContent
        }
        .buttonStyle(.plain)
        .accessibilityLabel(current.photoFileName == nil ? "Add a photo of this dish" : "Photo of this dish")
        .accessibilityHint("Opens the photo options")
    }

    @ViewBuilder
    private var photoContent: some View {
        if let image = DishPhotoLoader.image(named: current.photoFileName, maxPixel: 1400) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.black.opacity(0.45), in: Circle())
                        .padding(10)
                }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 28, weight: .light))
                Text("Add a photo")
                    .font(.subheadline.weight(.semibold))
                Text("A picture of the meal, kept with the dish.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.teal)
            .frame(maxWidth: .infinity)
            .frame(height: 130)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.teal.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.teal.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )
        }
    }

    /// Copies the picture into the app's own storage and puts it on the dish.
    private func applyPhoto(_ image: UIImage) {
        guard store.setPhoto(image, for: current) else { return }
        actionPulse += 1
    }

    private func removePhoto() {
        store.removePhoto(for: current)
        actionPulse += 1
    }

    // MARK: - Actions

    private var takePortionButton: some View {
        Button {
            let removed = store.takePortions(from: item, count: 1)
            if removed {
                ReminderCenter.shared.cancelMealReminder(for: item.id)
                dismiss()
            } else {
                if let updated = store.item(with: item.id) {
                    portions = updated.portions
                }
                actionPulse += 1
            }
        } label: {
            Label("Take a portion", systemImage: "hand.point.up.left")
                .fontWeight(.semibold)
        }
        .disabled(current.portions < 1)
    }

    private var takeAllButton: some View {
        Button {
            let removed = store.takePortions(from: item, count: current.portions)
            if removed {
                ReminderCenter.shared.cancelMealReminder(for: item.id)
                dismiss()
            }
        } label: {
            Label("Take all (\(current.portions) portion\(current.portions == 1 ? "" : "s"))", systemImage: "square.stack.3d.up.slash")
        }
        .foregroundStyle(.teal)
    }

    private var restockButton: some View {
        Button {
            showingRestock = true
        } label: {
            Label("Restock…", systemImage: "arrow.counterclockwise.circle")
        }
        .foregroundStyle(.teal)
    }

    // MARK: - Helpers

    private func icon(for kind: FreezerEventKind) -> String {
        switch kind {
        case .added: return "plus.circle"
        case .took: return "hand.point.up.left"
        case .restocked: return "arrow.counterclockwise.circle"
        }
    }

    private func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private var timeInFreezerText: String {
        let days = Calendar.current.dateComponents([.day], from: dateFrozen, to: Date()).day ?? 0
        if days <= 0 { return "Frozen today." }
        if days == 1 { return "Frozen 1 day ago — the longest-waiting dish shows up under Use next." }
        return "Frozen \(days) days ago. The oldest dishes rise to the top of Use next."
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let live = current
        name = live.name
        note = live.note
        dateFrozen = live.dateFrozen
        portions = live.portions
        location = store.locations.contains(live.location) ? live.location : (store.locations.first ?? "Top drawer")
        reminderDate = live.reminderDate
    }

    /// The label uses exactly what the form shows, so a freshly edited name,
    /// date, portion count or drawer ends up on the sticker.
    private var labelItem: FreezerItem {
        var copy = current
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.name = trimmed.isEmpty ? "Unnamed dish" : trimmed
        copy.dateFrozen = dateFrozen
        copy.portions = portions
        copy.location = location
        return copy
    }

    /// Applies the form edits on top of the store's latest copy so activity
    /// recorded by take/restock actions is never overwritten.
    private func saveEdits() {
        var updated = store.item(with: item.id) ?? item
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.name = trimmed.isEmpty ? "Unnamed dish" : trimmed
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.dateFrozen = dateFrozen
        updated.portions = portions
        updated.location = location
        updated.reminderDate = reminderDate
        store.update(updated)
    }

    // MARK: - Reminder

    /// A week from today in the evening — a good moment to plan a meal.
    private var suggestedReminderDate: Date {
        let calendar = Calendar.current
        let weekAway = calendar.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: weekAway) ?? weekAway
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { reminderDate != nil },
            set: { isOn in
                reminderDate = isOn ? suggestedReminderDate : nil
                applyReminder()
            }
        )
    }

    private var reminderDateBinding: Binding<Date> {
        Binding(
            get: { reminderDate ?? suggestedReminderDate },
            set: { newValue in
                reminderDate = newValue
                applyReminder()
            }
        )
    }

    private var reminderFooter: String {
        guard let reminderDate else {
            return "Off. Switch it on and this phone will nudge you when it's time to eat this dish."
        }
        return "One notification on this phone on \(reminderDate.formatted(date: .abbreviated, time: .shortened)). Dates and reminders only — not food-safety advice."
    }

    /// Saves the date against the dish and keeps the phone's notification in step.
    private func applyReminder() {
        guard let date = reminderDate else {
            store.setReminder(nil, for: item)
            ReminderCenter.shared.cancelMealReminder(for: item.id)
            return
        }

        // The picker can't choose the past, but a clock change could still
        // leave a date behind us.
        guard date > Date() else {
            reminderDate = nil
            store.setReminder(nil, for: item)
            ReminderCenter.shared.cancelMealReminder(for: item.id)
            return
        }

        store.setReminder(date, for: item)
        let scheduledItem = store.item(with: item.id) ?? item

        Task { @MainActor in
            let scheduled = await ReminderCenter.shared.setMealReminder(for: scheduledItem, at: date)
            if scheduled {
                actionPulse += 1
            } else {
                store.setReminder(nil, for: item)
                reminderDate = nil
                showReminderPermission = true
            }
        }
    }
}

// MARK: - Restock sheet

struct RestockSheet: View {
    let item: FreezerItem
    let onRestock: (Int, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var added = 1
    @State private var refreezeToday = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $added, in: 1...50) {
                        Text("Add portions: \(added)")
                    }
                    Toggle(isOn: $refreezeToday) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Re-freeze with today's date")
                            Text("Turn off to add portions to the same batch.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.teal)
                } header: {
                    Text(item.name.isEmpty ? "Unnamed dish" : item.name)
                } footer: {
                    Text(refreezeToday
                         ? "The dish will count as frozen today and move down the Use next list."
                         : "It keeps its original frozen date of \(item.dateFrozen.formatted(.dateTime.day().month(.wide))).")
                }

                Section {
                    Button {
                        onRestock(added, refreezeToday)
                        dismiss()
                    } label: {
                        Text("Restock \(added) portion\(added == 1 ? "" : "s")")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Restock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(.teal)
    }
}