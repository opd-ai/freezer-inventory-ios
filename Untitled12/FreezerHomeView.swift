//
//  FreezerHomeView.swift
//  Untitled12
//

import SwiftUI

struct FreezerHomeView: View {
    @StateObject private var store = FreezerStore()
    @State private var query = ""
    @State private var showingAdd = false
    @State private var editingItem: FreezerItem?

    private var searched: [FreezerItem] { store.search(query) }

    var body: some View {
        NavigationStack {
            Group {
                if store.inventory.items.isEmpty {
                    emptyState
                } else {
                    listContent
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Freezer")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                    }
                    .accessibilityLabel("Add to freezer")
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddItemSheet(store: store)
            }
            .sheet(item: $editingItem) { item in
                ItemDetailView(store: store, item: item)
            }
        }
        .tint(.teal)
    }

    // MARK: - Content

    private var listContent: some View {
        List {
            if query.isEmpty {
                useNextSection
                restSections
            } else {
                searchSection
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .searchable(text: $query, prompt: "Search meals…")
        .sensoryFeedback(.success, trigger: store.inventory.items.count)
    }

    private var useNextSection: some View {
        Section {
            ForEach(store.useNext) { item in
                row(for: item, isOldest: item.id == store.useNext.first?.id)
            }
        } header: {
            Label("Use next", systemImage: "snowflake")
                .foregroundStyle(.teal)
        } footer: {
            Text("Oldest frozen meals first — reach for these before anything else.")
        }
    }

    @ViewBuilder
    private var restSections: some View {
        ForEach(store.restByLocation, id: \.location) { group in
            Section(group.location) {
                ForEach(group.items) { item in
                    row(for: item, isOldest: false)
                }
            }
        }
    }

    private var searchSection: some View {
        Section(searched.isEmpty ? "No matches" : "Results") {
            if searched.isEmpty {
                Text("Nothing in the freezer matches “\(query)”.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(searched) { item in
                    row(for: item, isOldest: false)
                }
            }
        }
    }

    private func row(for item: FreezerItem, isOldest: Bool) -> some View {
        Button {
            editingItem = item
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name.isEmpty ? "Unnamed dish" : item.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("\(item.location) · \(item.portions) portion\(item.portions == 1 ? "" : "s") · Frozen \(item.dateFrozen.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isOldest {
                    Text("Oldest")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.amber.opacity(0.18)))
                        .foregroundStyle(Color.amber)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.teal.opacity(0.10))
                    .frame(width: 96, height: 96)
                Image(systemName: "snowflake")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(.teal)
            }
            Text("Your freezer is unlabelled")
                .font(.title3.weight(.semibold))
            Text("Log what you froze — the meal, the date, the portions and the drawer — and you'll always know what you can eat next.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                showingAdd = true
            } label: {
                Label("Add your first dish", systemImage: "plus")
                    .font(.headline)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
        .padding(.top, 80)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
}

extension Color {
    static let amber = Color(red: 0.87, green: 0.60, blue: 0.16)
}

#Preview {
    FreezerHomeView()
}