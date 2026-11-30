//
//  FreezerSpotsView.swift
//  Untitled12
//
//  The freezer's own map: every drawer, shelf and chest in the order it is
//  opened, with what sits in each. Spots can be added, renamed, reordered
//  and deleted — deleting one that still holds dishes asks where they go.
//

import SwiftUI

struct FreezerSpotsView: View {
    @ObservedObject var store: FreezerStore
    @Environment(\.dismiss) private var dismiss

    @State private var editing = false
    @State private var spotEditor: SpotEditorRequest?
    @State private var deleteTarget: String?
    @State private var missingDestination: MissingDestination?
    @State private var showNoDestination = false
    @State private var pulse = 0

    private var spots: [String] { store.locations }

    private var dishCount: Int { store.inventory.items.count }

    private var portionCount: Int {
        store.inventory.items.reduce(0) { $0 + $1.portions }
    }

    var body: some View {
        NavigationStack {
            List {
                if !spots.isEmpty {
                    summarySection
                }
                spotsSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .environment(\.editMode, .constant(editing ? .active : .inactive))
            .navigationTitle("Freezer spots")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(editing ? "Done" : "Reorder") {
                        withAnimation { editing.toggle() }
                    }
                    .disabled(spots.isEmpty)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        spotEditor = .add
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                    }
                    .accessibilityLabel("Add a spot")

                    Button("Close") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(.teal)
        .sheet(item: $spotEditor) { request in
            SpotNameSheet(
                title: request.isRename ? "Rename spot" : "New spot",
                initialName: request.name,
                prompt: "e.g. Garage chest",
                footer: request.isRename
                    ? "Every dish in this spot moves with the name."
                    : "Name a drawer, a shelf or a chest. You can rename and reorder it later.",
                takenNames: spots,
                onSave: { name in
                    switch request {
                    case .add:
                        store.addLocation(name)
                    case .rename(let old):
                        store.renameLocation(from: old, to: name)
                    }
                    pulse += 1
                }
            )
        }
        .confirmationDialog(
            deleteDialogTitle,
            isPresented: deleteBinding,
            titleVisibility: .visible,
            presenting: deleteTarget
        ) { spot in
            if store.summary(for: spot).dishes == 0 {
                Button("Delete spot", role: .destructive) {
                    deleteSpot(spot, movingDishesTo: nil)
                }
            } else {
                ForEach(others(besides: spot), id: \.self) { destination in
                    Button("Move to \(destination)", role: .destructive) {
                        deleteSpot(spot, movingDishesTo: destination)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { spot in
            Text(deleteMessage(for: spot))
        }
        .alert(
            "Nowhere to move them",
            isPresented: $showNoDestination,
            presenting: missingDestination
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { missing in
            Text("“\(missing.spot)” still holds \(dishes(missing.dishes)) and \(portions(missing.portions)). Add another spot first — the dishes need somewhere to go.")
        }
        .sensoryFeedback(.success, trigger: pulse)
    }

    // MARK: - Summary

    private var summarySection: some View {
        Section {
            HStack(spacing: 0) {
                statTile(value: "\(spots.count)", label: spots.count == 1 ? "spot" : "spots")
                statDivider
                statTile(value: "\(dishCount)", label: dishCount == 1 ? "dish" : "dishes")
                statDivider
                statTile(value: "\(portionCount)", label: portionCount == 1 ? "portion" : "portions")
            }
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.teal.opacity(0.08))
            )
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func statTile(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.teal)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color.teal.opacity(0.18))
            .frame(width: 1, height: 30)
    }

    // MARK: - Spots

    @ViewBuilder
    private var spotsSection: some View {
        if spots.isEmpty {
            Section {
                emptyState
            }
        } else {
            Section {
                ForEach(spots, id: \.self) { spot in
                    row(for: spot)
                }
                .onMove(perform: moveSpots)
            } header: {
                Label("The order you open them", systemImage: "arrow.up.arrow.down")
                    .foregroundStyle(.teal)
            } footer: {
                Text("Tap Reorder and drag a spot to match the way you open the freezer — the home screen lists drawers in this order. Tap a spot to rename it, or swipe left to delete it.")
            }
        }
    }

    private func row(for spot: String) -> some View {
        let held = store.summary(for: spot)
        return Button {
            guard !editing else { return }
            spotEditor = .rename(spot)
        } label: {
            HStack(spacing: 12) {
                spotIcon
                VStack(alignment: .leading, spacing: 3) {
                    Text(spot)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(detail(held))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if !editing {
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                requestDelete(spot)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityHint("Renames this spot")
    }

    private var spotIcon: some View {
        Image(systemName: "tray.2")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.teal)
            .frame(width: 34, height: 34)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.teal.opacity(0.12))
            )
            .accessibilityHidden(true)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.teal.opacity(0.10))
                    .frame(width: 76, height: 76)
                Image(systemName: "tray.2")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.teal)
            }
            Text("No spots yet")
                .font(.headline)
            Text("Add the drawers, shelves and chests your freezer has, so every dish has a home you can find again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                spotEditor = .add
            } label: {
                Label("Add a spot", systemImage: "plus")
                    .font(.headline)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 8)
    }

    // MARK: - Actions

    private func moveSpots(from offsets: IndexSet, to destination: Int) {
        store.moveLocations(from: offsets, to: destination)
    }

    private func requestDelete(_ spot: String) {
        let held = store.summary(for: spot)
        if held.dishes > 0 && others(besides: spot).isEmpty {
            missingDestination = MissingDestination(spot: spot, dishes: held.dishes, portions: held.portions)
            showNoDestination = true
            return
        }
        deleteTarget = spot
    }

    private func deleteSpot(_ spot: String, movingDishesTo destination: String?) {
        store.deleteLocation(spot, movingDishesTo: destination)
        if editing { editing = false }
        pulse += 1
    }

    private func others(besides spot: String) -> [String] {
        spots.filter { $0 != spot }
    }

    // MARK: - Copy

    private func dishes(_ count: Int) -> String {
        "\(count) \(count == 1 ? "dish" : "dishes")"
    }

    private func portions(_ count: Int) -> String {
        "\(count) \(count == 1 ? "portion" : "portions")"
    }

    private func detail(_ held: (dishes: Int, portions: Int)) -> String {
        guard held.dishes > 0 else { return "Empty" }
        return "\(dishes(held.dishes)) · \(portions(held.portions))"
    }

    private var deleteDialogTitle: Text {
        guard let spot = deleteTarget else { return Text("Delete spot") }
        if store.summary(for: spot).dishes == 0 {
            return Text("Delete “\(spot)”?")
        }
        return Text("Where should the dishes go?")
    }

    private func deleteMessage(for spot: String) -> String {
        let held = store.summary(for: spot)
        guard held.dishes > 0 else {
            return "This spot is empty. Deleting it takes the name off your list."
        }
        return "“\(spot)” holds \(dishes(held.dishes)) and \(portions(held.portions)). Choose where they should go, then the spot is removed."
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { isPresented in
                if !isPresented { deleteTarget = nil }
            }
        )
    }

    // MARK: - Presented state

    private enum SpotEditorRequest: Identifiable {
        case add
        case rename(String)

        var id: String {
            switch self {
            case .add: return "add"
            case .rename(let name): return "rename-\(name)"
            }
        }

        var isRename: Bool {
            if case .rename = self { return true }
            return false
        }

        var name: String {
            switch self {
            case .add: return ""
            case .rename(let name): return name
            }
        }
    }

    private struct MissingDestination {
        let spot: String
        let dishes: Int
        let portions: Int
    }
}

// MARK: - Name sheet

/// One small form for both adding a spot and renaming one, so a duplicate
/// name is caught where it is typed rather than silently dropped.
private struct SpotNameSheet: View {
    let title: String
    let initialName: String
    let prompt: String
    let footer: String
    let takenNames: [String]
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    private var trimmed: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isDuplicate: Bool {
        takenNames.contains { existing in
            existing != initialName && existing.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    private var canSave: Bool { !trimmed.isEmpty && !isDuplicate }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(prompt, text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                } footer: {
                    if isDuplicate {
                        Text("There's already a spot called “\(trimmed)”.")
                            .foregroundStyle(.red)
                    } else {
                        Text(footer)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .task {
                name = initialName
                try? await Task.sleep(nanoseconds: 350_000_000)
                focused = true
            }
        }
        .tint(.teal)
        .presentationDetents([.medium])
    }

    private func save() {
        guard canSave else { return }
        onSave(trimmed)
        dismiss()
    }
}

#Preview {
    FreezerSpotsView(store: FreezerStore())
}
