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
    @State private var labelRequest: LabelRequest?
    @State private var showingBackup = false
    @State private var showingReminders = false
    @State private var showingSpots = false
    @State private var showingReview = false
    @State private var actionPulse = 0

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
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showingReview = true
                        } label: {
                            Label("Month in review", systemImage: "chart.bar.xaxis")
                        }
                        Button {
                            showingSpots = true
                        } label: {
                            Label("Freezer spots", systemImage: "tray.2")
                        }
                        Button {
                            showingReminders = true
                        } label: {
                            Label("Reminders", systemImage: "bell.badge")
                        }
                        if !store.inventory.items.isEmpty {
                            Button {
                                labelRequest = LabelRequest(items: store.lastSessionItems)
                            } label: {
                                Label("Label all new items", systemImage: "tag")
                            }
                        }
                        Button {
                            showingBackup = true
                        } label: {
                            Label("Back up & restore", systemImage: "externaldrive")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                    }
                    .accessibilityLabel("More actions")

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
            .sheet(item: $labelRequest) { request in
                LabelSheetView(items: request.items)
            }
            .sheet(isPresented: $showingBackup) {
                BackupSheet(store: store)
            }
            .sheet(isPresented: $showingReminders) {
                ReminderSettingsView(store: store)
            }
            .sheet(isPresented: $showingSpots) {
                FreezerSpotsView(store: store)
            }
            .sheet(isPresented: $showingReview) {
                MonthInReviewView(store: store)
            }
            .task {
                store.clearPassedReminders()
                await ReminderCenter.shared.reconcile(items: store.useNextOrder)
            }
            .onChange(of: store.inventory.items) { _, _ in
                Task { await ReminderCenter.shared.reconcile(items: store.useNextOrder) }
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
        .sensoryFeedback(.success, trigger: [store.inventory.items.count, actionPulse])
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
                DishPhotoThumbnail(fileName: item.photoFileName)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name.isEmpty ? "Unnamed dish" : item.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("\(item.location) · \(item.portions) portion\(item.portions == 1 ? "" : "s") · Frozen \(item.dateFrozen.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let noteLine = item.noteFirstLine {
                        Text(noteLine)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if item.reminderDate != nil {
                    Image(systemName: "bell.fill")
                        .font(.caption2)
                        .foregroundStyle(.teal)
                        .accessibilityLabel("Reminder set")
                }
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
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                makeLabel(for: item)
            } label: {
                Label("Label", systemImage: "tag")
            }
            .tint(.gray)

            Button {
                takeAllPortions(from: item)
            } label: {
                Label("Take all", systemImage: "square.stack.3d.up.slash")
            }
            .tint(.orange)

            Button {
                takeOnePortion(from: item)
            } label: {
                Label("Take 1", systemImage: "hand.point.up.left")
            }
            .tint(.teal)
        }
        .contextMenu {
            Button {
                takeOnePortion(from: item)
            } label: {
                Label("Take 1 portion", systemImage: "hand.point.up.left")
            }

            Button {
                takeAllPortions(from: item)
            } label: {
                Label("Take all", systemImage: "square.stack.3d.up.slash")
            }

            Button {
                makeLabel(for: item)
            } label: {
                Label("Make a label", systemImage: "tag")
            }
        }
    }

    // MARK: - Row actions

    @MainActor
    private func takeOnePortion(from item: FreezerItem) {
        take(from: item, count: 1)
    }

    @MainActor
    private func takeAllPortions(from item: FreezerItem) {
        guard let live = store.item(with: item.id), live.portions > 0 else { return }
        take(from: live, count: live.portions)
    }

    /// Drops the count in place, removes the dish once the last portion has
    /// gone and keeps the phone's notification in step with it.
    @MainActor
    private func take(from item: FreezerItem, count: Int) {
        let removed = store.takePortions(from: item, count: count)
        if removed {
            ReminderCenter.shared.cancelMealReminder(for: item.id)
        }
        actionPulse += 1
    }

    private func makeLabel(for item: FreezerItem) {
        labelRequest = LabelRequest(items: [store.item(with: item.id) ?? item])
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