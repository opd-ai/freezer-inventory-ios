//
//  ItemDetailView.swift
//  Untitled12
//

import SwiftUI

struct ItemDetailView: View {
    @ObservedObject var store: FreezerStore
    @Environment(\.dismiss) private var dismiss

    let item: FreezerItem

    @State private var name: String = ""
    @State private var dateFrozen = Date()
    @State private var portions = 1
    @State private var location = "Top drawer"
    @State private var showNewLocation = false
    @State private var newLocation = ""
    @State private var confirmDelete = false
    @State private var showingRestock = false
    @State private var actionPulse = 0
    @State private var loaded = false

    /// Live copy from the store so take/restock actions reflect immediately.
    private var current: FreezerItem {
        store.item(with: item.id) ?? item
    }

    var body: some View {
        NavigationStack {
            Form {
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
            .sensoryFeedback(.success, trigger: actionPulse)
            .onAppear(perform: load)
        }
        .tint(.teal)
    }

    // MARK: - Actions

    private var takePortionButton: some View {
        Button {
            let removed = store.takePortions(from: item, count: 1)
            if removed {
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
            if removed { dismiss() }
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
        dateFrozen = live.dateFrozen
        portions = live.portions
        location = store.locations.contains(live.location) ? live.location : (store.locations.first ?? "Top drawer")
    }

    /// Applies the form edits on top of the store's latest copy so activity
    /// recorded by take/restock actions is never overwritten.
    private func saveEdits() {
        var updated = store.item(with: item.id) ?? item
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.name = trimmed.isEmpty ? "Unnamed dish" : trimmed
        updated.dateFrozen = dateFrozen
        updated.portions = portions
        updated.location = location
        store.update(updated)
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