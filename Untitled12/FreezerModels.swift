//
//  FreezerModels.swift
//  Untitled12
//

import SwiftUI
import UIKit
import WidgetKit

enum FreezerEventKind: Codable, Equatable, Hashable {
    case added
    case took(count: Int)
    case restocked(count: Int)
}

struct FreezerEvent: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var date: Date
    var kind: FreezerEventKind

    var text: String {
        switch kind {
        case .added:
            return "Added to freezer"
        case .took(let count):
            return count == 1 ? "Took 1 portion" : "Took \(count) portions"
        case .restocked(let count):
            return count == 1 ? "Restocked 1 portion" : "Restocked \(count) portions"
        }
    }
}

/// One line in the running log of what went into and out of the freezer.
/// It outlives the dish it describes, so a dish eaten to its last portion
/// still shows up in the month in review.
struct FreezerHistoryEntry: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var date: Date
    var kind: FreezerEventKind
    var dishName: String
    var dishID: UUID
    var location: String
    /// When the dish was frozen at the moment of the event — a restock that
    /// re-freezes a dish doesn't rewrite how long the earlier portions waited.
    var frozenDate: Date
}

struct FreezerItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var dateFrozen: Date
    var portions: Int
    var location: String
    var createdAt: Date = Date()
    var events: [FreezerEvent] = []
    /// When the user wants to be nudged about this dish, if at all.
    var reminderDate: Date?
    /// The file name of this dish's photo inside the app's own photo folder,
    /// when it has one.
    var photoFileName: String?
    /// A short reminder the user keeps with the dish — "Reheat 8 min, feeds 3",
    /// "No nuts". Empty when there's nothing to say.
    var note: String = ""

    init(
        name: String,
        dateFrozen: Date,
        portions: Int,
        location: String,
        events: [FreezerEvent]? = nil,
        reminderDate: Date? = nil,
        photoFileName: String? = nil,
        note: String = ""
    ) {
        self.id = UUID()
        self.name = name
        self.dateFrozen = dateFrozen
        self.portions = portions
        self.location = location
        self.createdAt = Date()
        self.events = events ?? [FreezerEvent(date: Date(), kind: .added)]
        self.reminderDate = reminderDate
        self.photoFileName = photoFileName
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        dateFrozen = try container.decode(Date.self, forKey: .dateFrozen)
        portions = try container.decode(Int.self, forKey: .portions)
        location = try container.decode(String.self, forKey: .location)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        events = try container.decodeIfPresent([FreezerEvent].self, forKey: .events) ?? [FreezerEvent(date: createdAt, kind: .added)]
        reminderDate = try container.decodeIfPresent(Date.self, forKey: .reminderDate)
        photoFileName = try container.decodeIfPresent(String.self, forKey: .photoFileName)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
    }

    /// The name as it appears in lists and notifications.
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unnamed dish" : trimmed
    }

    /// The note's first line, trimmed — all a list row has room for. Nil when
    /// the dish carries nothing.
    var noteFirstLine: String? {
        let first = note.split(whereSeparator: \.isNewline).first.map(String.init) ?? note
        let trimmed = first.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The most recent activity, newest first.
    var activityTrail: [FreezerEvent] {
        events.sorted { $0.date > $1.date }
    }
}

struct FreezerInventory: Codable {
    var items: [FreezerItem] = []
    var locations: [String] = ["Top drawer", "Bottom drawer", "Chest"]
    /// Every addition, take and restock, kept even after a dish leaves the
    /// freezer, so the month in review can look back over the whole window.
    var history: [FreezerHistoryEntry] = []

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decodeIfPresent([FreezerItem].self, forKey: .items) ?? []
        locations = try container.decodeIfPresent([String].self, forKey: .locations)
            ?? ["Top drawer", "Bottom drawer", "Chest"]
        history = try container.decodeIfPresent([FreezerHistoryEntry].self, forKey: .history) ?? []
    }
}

final class FreezerStore: ObservableObject {
    /// The App Group shared with the home screen widget, so both sides read
    /// and write the same inventory file.
    static let appGroupIdentifier = "group.com.organizationName.Untitled12.shared"

    @Published private(set) var inventory: FreezerInventory {
        didSet { save() }
    }

    private static let fileName = "freezer_inventory.json"

    init() {
        var loaded = FreezerStore.load() ?? FreezerInventory()
        loaded.history = FreezerStore.fillingIn(loaded)
        inventory = loaded
    }

    /// Fills the log from the dishes' own activity trails for any dish that
    /// predates the log, so the month in review can look back over dishes
    /// added before it existed. A dish that already has lines is left alone,
    /// so this never doubles anything up.
    private static func fillingIn(_ inventory: FreezerInventory) -> [FreezerHistoryEntry] {
        let known = Set(inventory.history.map(\.dishID))
        let filled = inventory.items
            .filter { !known.contains($0.id) }
            .flatMap { item in
                item.events.map { event in
                    FreezerHistoryEntry(
                        date: event.date,
                        kind: event.kind,
                        dishName: item.displayName,
                        dishID: item.id,
                        location: item.location,
                        frozenDate: item.dateFrozen
                    )
                }
            }
        guard !filled.isEmpty else { return inventory.history }
        return (inventory.history + filled).sorted { $0.date < $1.date }
    }

    /// The running log of additions, takes and restocks.
    var history: [FreezerHistoryEntry] { inventory.history }

    /// Keeps the log in step with the dish's own activity trail.
    private func record(_ kind: FreezerEventKind, for item: FreezerItem, at date: Date = Date()) {
        inventory.history.append(
            FreezerHistoryEntry(
                date: date,
                kind: kind,
                dishName: item.displayName,
                dishID: item.id,
                location: item.location,
                frozenDate: item.dateFrozen
            )
        )
    }

    /// The shared container when the App Group is in place, and the app's own
    /// Documents folder otherwise.
    private static func fileURL() -> URL {
        if let shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            return shared.appendingPathComponent(fileName)
        }
        return legacyFileURL()
    }

    private static func legacyFileURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(fileName)
    }

    /// Reads the shared file, carrying an inventory the app kept in its own
    /// folder over to the shared container the first time round.
    private static func load() -> FreezerInventory? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let shared = fileURL()
        if let data = try? Data(contentsOf: shared),
           let inventory = try? decoder.decode(FreezerInventory.self, from: data) {
            return inventory
        }

        let legacy = legacyFileURL()
        guard legacy != shared,
              let data = try? Data(contentsOf: legacy),
              let inventory = try? decoder.decode(FreezerInventory.self, from: data) else { return nil }
        write(data, to: shared)
        return inventory
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(inventory) else { return }
        FreezerStore.write(data, to: FreezerStore.fileURL())
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func write(_ data: Data, to url: URL) {
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Locations

    var locations: [String] { inventory.locations }

    func addLocation(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !inventory.locations.contains(trimmed) else { return }
        inventory.locations.append(trimmed)
    }

    /// Renames a spot and takes every dish in it along. Returns false when
    /// the new name is blank or already belongs to another spot.
    @discardableResult
    func renameLocation(from old: String, to new: String) -> Bool {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard trimmed == old || !inventory.locations.contains(trimmed) else { return false }
        if let idx = inventory.locations.firstIndex(of: old) {
            inventory.locations[idx] = trimmed
        } else {
            inventory.locations.append(trimmed)
        }
        for i in inventory.items.indices where inventory.items[i].location == old {
            inventory.items[i].location = trimmed
        }
        return true
    }

    /// Moves spots into the order the freezer is actually opened in.
    func moveLocations(from offsets: IndexSet, to destination: Int) {
        inventory.locations.move(fromOffsets: offsets, toOffset: destination)
    }

    /// How many dishes and portions sit in a spot.
    func summary(for location: String) -> (dishes: Int, portions: Int) {
        let dishes = inventory.items.filter { $0.location == location }
        return (dishes.count, dishes.reduce(0) { $0 + $1.portions })
    }

    /// Removes a spot. The dishes still in it move to `destination`; pass nil
    /// only for a spot that is empty. Returns false when dishes would be
    /// dropped rather than moved.
    @discardableResult
    func deleteLocation(_ name: String, movingDishesTo destination: String? = nil) -> Bool {
        let held = inventory.items.indices.filter { inventory.items[$0].location == name }

        if !held.isEmpty {
            guard let destination else { return false }
            let trimmed = destination.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != name else { return false }
            addLocation(trimmed)
            for index in held {
                inventory.items[index].location = trimmed
            }
        }

        inventory.locations.removeAll { $0 == name }
        return true
    }

    // MARK: - Items

    func add(_ item: FreezerItem) {
        inventory.items.append(item)
        addLocation(item.location)
        record(.added, for: item, at: item.createdAt)
    }

    func update(_ item: FreezerItem) {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return }
        inventory.items[idx] = item
        addLocation(item.location)
    }

    func item(with id: UUID) -> FreezerItem? {
        inventory.items.first { $0.id == id }
    }

    /// Removes the given number of portions. When none remain, the dish
    /// is deleted from the inventory. Returns true if the dish is now gone.
    @discardableResult
    func takePortions(from item: FreezerItem, count: Int) -> Bool {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return true }
        let live = inventory.items[idx]
        let taken = min(count, live.portions)
        guard taken > 0 else { return false }
        inventory.items[idx].portions -= taken
        inventory.items[idx].events.append(FreezerEvent(date: Date(), kind: .took(count: taken)))
        // Logged before the dish can go, so the last portion still counts.
        record(.took(count: taken), for: live)
        if inventory.items[idx].portions <= 0 {
            DishPhotoStore.delete(inventory.items[idx].photoFileName)
            inventory.items.remove(at: idx)
            return true
        }
        return false
    }

    /// Adds portions back; optionally re-freezes the dish with today's date.
    func restock(_ item: FreezerItem, portions added: Int, refreezeToday: Bool) {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return }
        let live = inventory.items[idx]
        inventory.items[idx].portions += added
        if refreezeToday {
            inventory.items[idx].dateFrozen = Date()
        }
        inventory.items[idx].events.append(FreezerEvent(date: Date(), kind: .restocked(count: added)))
        record(.restocked(count: added), for: live)
    }

    func delete(_ item: FreezerItem) {
        if let existing = inventory.items.first(where: { $0.id == item.id }) {
            DishPhotoStore.delete(existing.photoFileName)
        }
        inventory.items.removeAll { $0.id == item.id }
    }

    // MARK: - Photos

    /// Copies a picked or captured picture into the app's own storage and
    /// puts it on the dish, clearing the photo it replaces. Returns false
    /// when the dish has gone or the image couldn't be written.
    @discardableResult
    func setPhoto(_ image: UIImage, for item: FreezerItem) -> Bool {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return false }
        guard let fileName = DishPhotoStore.save(image) else { return false }
        let previous = inventory.items[idx].photoFileName
        inventory.items[idx].photoFileName = fileName
        DishPhotoStore.delete(previous)
        return true
    }

    /// Takes the dish's photo off it and out of the app's storage.
    func removePhoto(for item: FreezerItem) {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return }
        DishPhotoStore.delete(inventory.items[idx].photoFileName)
        inventory.items[idx].photoFileName = nil
    }

    // MARK: - Reminders

    /// Stores the dish's nudge date, or clears it with nil.
    func setReminder(_ date: Date?, for item: FreezerItem) {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return }
        inventory.items[idx].reminderDate = date
    }

    /// Drops reminders that have already come round, so a dish doesn't keep
    /// showing a nudge that has been and gone.
    func clearPassedReminders() {
        guard inventory.items.contains(where: { $0.reminderDate != nil }) else { return }
        let now = Date()
        var items = inventory.items
        var changed = false
        for idx in items.indices {
            if let date = items[idx].reminderDate, date <= now {
                items[idx].reminderDate = nil
                changed = true
            }
        }
        guard changed else { return }
        inventory.items = items
    }

    func delete(at offsets: IndexSet, in items: [FreezerItem]) {
        for index in offsets { delete(items[index]) }
    }

    // MARK: - Backup

    /// Either folds a backup into the inventory or replaces it wholesale.
    /// Returns how many dishes were added.
    @discardableResult
    func applyBackup(items backupItems: [FreezerItem], locations backupLocations: [String], merge: Bool) -> Int {
        let added: Int

        if merge {
            let existing = Set(inventory.items.map(\.id))
            let incoming = backupItems.filter { !existing.contains($0.id) }
            inventory.items.append(contentsOf: incoming)
            for location in backupLocations where !inventory.locations.contains(location) {
                inventory.locations.append(location)
            }
            added = incoming.count
        } else {
            // Photos belong to the dishes that were in the freezer, so the
            // ones the restored backup doesn't bring back go with them.
            let kept = Set(backupItems.compactMap(\.photoFileName))
            for item in inventory.items {
                if let name = item.photoFileName, !kept.contains(name) {
                    DishPhotoStore.delete(name)
                }
            }
            inventory.items = backupItems
            inventory.locations = backupLocations
            added = backupItems.count
        }

        // Every spot a dish sits in stays selectable, even if the backup
        // didn't list it.
        for item in inventory.items {
            addLocation(item.location)
        }

        return added
    }

    // MARK: - Derived views

    /// All items sorted oldest-frozen first — the "use next" order.
    var useNextOrder: [FreezerItem] {
        inventory.items.sorted {
            if $0.dateFrozen != $1.dateFrozen { return $0.dateFrozen < $1.dateFrozen }
            return $0.createdAt < $1.createdAt
        }
    }

    /// The handful of items to reach for first.
    var useNext: [FreezerItem] {
        Array(useNextOrder.prefix(5))
    }

    /// Remaining items grouped by freezer location, locations in saved order.
    var restByLocation: [(location: String, items: [FreezerItem])] {
        let nextIDs = Set(useNext.map(\.id))
        let rest = inventory.items.filter { !nextIDs.contains($0.id) }
        var groups: [(String, [FreezerItem])] = []
        for location in inventory.locations {
            let inLoc = rest.filter { $0.location == location }.sorted { $0.dateFrozen < $1.dateFrozen }
            if !inLoc.isEmpty { groups.append((location, inLoc)) }
        }
        // Items in a location that was renamed away / otherwise unknown
        let known = Set(inventory.locations)
        let orphans = rest.filter { !known.contains($0.location) }.sorted { $0.dateFrozen < $1.dateFrozen }
        if !orphans.isEmpty { groups.append(("Freezer", orphans)) }
        return groups.map { (location: $0.0, items: $0.1) }
    }

    /// Recent meal names for quick-add chips.
    var recentNames: [String] {
        var seen = Set<String>()
        return inventory.items
            .sorted { $0.createdAt > $1.createdAt }
            .compactMap { item -> String? in
                let n = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !n.isEmpty, seen.insert(n.lowercased()).inserted else { return nil }
                return n
            }
            .prefix(4)
            .map { $0 }
    }

    /// The dishes added in the most recent batch-cooking session: the run of
    /// additions at the end of the history, where each is no more than three
    /// hours after the one added before it.
    var lastSessionItems: [FreezerItem] {
        let ordered = inventory.items.sorted { $0.createdAt < $1.createdAt }
        guard let newest = ordered.last else { return [] }

        var batch = [newest]
        var previousDate = newest.createdAt
        for item in ordered.dropLast().reversed() {
            guard previousDate.timeIntervalSince(item.createdAt) <= FreezerStore.sessionGap else { break }
            batch.append(item)
            previousDate = item.createdAt
        }
        return batch.reversed()
    }

    private static let sessionGap: TimeInterval = 3 * 60 * 60

    func search(_ query: String) -> [FreezerItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return useNextOrder }
        return useNextOrder.filter {
            $0.name.lowercased().contains(q) || $0.location.lowercased().contains(q)
        }
    }
}