//
//  FreezerModels.swift
//  Untitled12
//

import SwiftUI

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

struct FreezerItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var dateFrozen: Date
    var portions: Int
    var location: String
    var createdAt: Date = Date()
    var events: [FreezerEvent] = []

    init(name: String, dateFrozen: Date, portions: Int, location: String, events: [FreezerEvent]? = nil) {
        self.id = UUID()
        self.name = name
        self.dateFrozen = dateFrozen
        self.portions = portions
        self.location = location
        self.createdAt = Date()
        self.events = events ?? [FreezerEvent(date: Date(), kind: .added)]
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
    }

    /// The most recent activity, newest first.
    var activityTrail: [FreezerEvent] {
        events.sorted { $0.date > $1.date }
    }
}

struct FreezerInventory: Codable {
    var items: [FreezerItem] = []
    var locations: [String] = ["Top drawer", "Bottom drawer", "Chest"]
}

final class FreezerStore: ObservableObject {
    @Published private(set) var inventory: FreezerInventory {
        didSet { save() }
    }

    private static let fileName = "freezer_inventory.json"

    init() {
        inventory = FreezerStore.load() ?? FreezerInventory()
    }

    private static func fileURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(fileName)
    }

    private static func load() -> FreezerInventory? {
        guard let data = try? Data(contentsOf: fileURL()) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(FreezerInventory.self, from: data)
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(inventory) {
            try? data.write(to: FreezerStore.fileURL(), options: .atomic)
        }
    }

    // MARK: - Locations

    var locations: [String] { inventory.locations }

    func addLocation(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !inventory.locations.contains(trimmed) else { return }
        inventory.locations.append(trimmed)
    }

    func renameLocation(from old: String, to new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let idx = inventory.locations.firstIndex(of: old) {
            inventory.locations[idx] = trimmed
        } else {
            inventory.locations.append(trimmed)
        }
        for i in inventory.items.indices where inventory.items[i].location == old {
            inventory.items[i].location = trimmed
        }
    }

    // MARK: - Items

    func add(_ item: FreezerItem) {
        inventory.items.append(item)
        addLocation(item.location)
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
        let taken = min(count, inventory.items[idx].portions)
        inventory.items[idx].portions -= taken
        inventory.items[idx].events.append(FreezerEvent(date: Date(), kind: .took(count: taken)))
        if inventory.items[idx].portions <= 0 {
            inventory.items.remove(at: idx)
            return true
        }
        return false
    }

    /// Adds portions back; optionally re-freezes the dish with today's date.
    func restock(_ item: FreezerItem, portions added: Int, refreezeToday: Bool) {
        guard let idx = inventory.items.firstIndex(where: { $0.id == item.id }) else { return }
        inventory.items[idx].portions += added
        if refreezeToday {
            inventory.items[idx].dateFrozen = Date()
        }
        inventory.items[idx].events.append(FreezerEvent(date: Date(), kind: .restocked(count: added)))
    }

    func delete(_ item: FreezerItem) {
        inventory.items.removeAll { $0.id == item.id }
    }

    func delete(at offsets: IndexSet, in items: [FreezerItem]) {
        for index in offsets { delete(items[index]) }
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

    func search(_ query: String) -> [FreezerItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return useNextOrder }
        return useNextOrder.filter {
            $0.name.lowercased().contains(q) || $0.location.lowercased().contains(q)
        }
    }
}