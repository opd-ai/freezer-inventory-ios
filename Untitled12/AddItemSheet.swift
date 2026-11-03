//
//  AddItemSheet.swift
//  Untitled12
//

import SwiftUI

struct AddItemSheet: View {
    @ObservedObject var store: FreezerStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var dateFrozen = Date()
    @State private var portions = 1
    @State private var location = "Top drawer"
    @State private var showNewLocation = false
    @State private var newLocation = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Meal name", text: $name)
                        .font(.headline)
                        .submitLabel(.done)

                    if !store.recentNames.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.recentNames, id: \.self) { recent in
                                    Button {
                                        name = recent
                                    } label: {
                                        Text(recent)
                                            .font(.subheadline.weight(.medium))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(Color.teal.opacity(0.10)))
                                            .foregroundStyle(.teal)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                    }
                } header: {
                    Text("What did you freeze?")
                }

                Section("When & how much") {
                    DatePicker("Date frozen", selection: $dateFrozen, displayedComponents: .date)
                    Stepper(value: $portions, in: 1...99) {
                        Text("Portions: \(portions)")
                            .font(.body)
                    }
                }

                Section("Location") {
                    Picker("Freezer spot", selection: $location) {
                        ForEach(store.locations, id: \.self) { loc in
                            Text(loc).tag(loc)
                        }
                        Text("New location…").tag("__new__")
                    }
                    .onChange(of: location) { _, newValue in
                        if newValue == "__new__" {
                            showNewLocation = true
                            location = store.locations.first ?? "Top drawer"
                        }
                    }

                    if !store.locations.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "calendar")
                                .foregroundStyle(.secondary)
                                .font(.footnote)
                            Text(summaryText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Add to freezer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.add(FreezerItem(
                            name: trimmed.isEmpty ? "Unnamed dish" : trimmed,
                            dateFrozen: dateFrozen,
                            portions: portions,
                            location: location
                        ))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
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
                Text("Name the drawer, shelf or chest where this dish lives.")
            }
        }
        .tint(.teal)
    }

    private var portionWord: String {
        portions == 1 ? "portion" : "portions"
    }

    private var summaryText: String {
        let date = dateFrozen.formatted(.dateTime.day().month(.wide))
        return "Frozen \(date) · \(portions) \(portionWord) in \(location)"
    }

    private var titleText: String {
        name.isEmpty ? "Unnamed dish" : name
    }
}

#Preview {
    AddItemSheet(store: FreezerStore())
}