import WidgetKit
import SwiftUI

// MARK: - Shared inventory

/// One dish, as the widget needs it.
struct UseNextDish: Identifiable, Hashable {
    let id: UUID
    let name: String
    let location: String
    let dateFrozen: Date
}

/// Reads the same inventory file the app writes into the App Group container,
/// so the widget stays in step without the app being open.
enum SharedFreezer {
    static let appGroupIdentifier = "group.com.organizationName.Untitled12.shared"
    static let fileName = "freezer_inventory.json"

    /// How many dishes the widget shows.
    static let useNextLimit = 3

    private struct File: Decodable {
        var items: [Item]?
    }

    private struct Item: Decodable {
        var id: UUID?
        var name: String?
        var dateFrozen: String?
        var portions: Int?
        var location: String?
    }

    /// The three oldest dishes still in the freezer.
    static func useNext(at now: Date = Date()) -> [UseNextDish] {
        let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
        guard let url = directory?.appendingPathComponent(fileName),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            return []
        }

        let dishes = (file.items ?? []).compactMap { item -> UseNextDish? in
            guard let dateFrozen = item.dateFrozen.flatMap(widgetDate(from:)) else { return nil }
            guard (item.portions ?? 0) > 0 else { return nil }

            let name = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let location = (item.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return UseNextDish(
                id: item.id ?? UUID(),
                name: name.isEmpty ? "Unnamed dish" : name,
                location: location.isEmpty ? "Freezer" : location,
                dateFrozen: dateFrozen
            )
        }

        let ordered = dishes.sorted {
            if $0.dateFrozen != $1.dateFrozen { return $0.dateFrozen < $1.dateFrozen }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return Array(ordered.prefix(useNextLimit))
    }

    private static let isoFormatters: [ISO8601DateFormatter] = {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return [plain, fractional]
    }()

    private static func widgetDate(from string: String) -> Date? {
        for formatter in isoFormatters {
            if let date = formatter.date(from: string) { return date }
        }
        return nil
    }

    /// Sample dishes for the widget gallery and previews.
    static var samples: [UseNextDish] {
        let day: TimeInterval = 24 * 60 * 60
        let now = Date()
        return [
            UseNextDish(id: UUID(), name: "Beef chilli", location: "Top drawer", dateFrozen: now.addingTimeInterval(-23 * day)),
            UseNextDish(id: UUID(), name: "Lentil soup", location: "Chest", dateFrozen: now.addingTimeInterval(-14 * day)),
            UseNextDish(id: UUID(), name: "Chicken curry", location: "Bottom drawer", dateFrozen: now.addingTimeInterval(-6 * day))
        ]
    }
}

// MARK: - Entry

struct UseNextEntry: TimelineEntry {
    let date: Date
    let dishes: [UseNextDish]
}

struct UseNextProvider: TimelineProvider {
    func placeholder(in context: Context) -> UseNextEntry {
        UseNextEntry(date: Date(), dishes: SharedFreezer.samples)
    }

    func getSnapshot(in context: Context, completion: @escaping (UseNextEntry) -> Void) {
        let now = Date()
        let dishes = context.isPreview ? SharedFreezer.samples : SharedFreezer.useNext(at: now)
        completion(UseNextEntry(date: now, dishes: dishes))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UseNextEntry>) -> Void) {
        let now = Date()
        let entry = UseNextEntry(date: now, dishes: SharedFreezer.useNext(at: now))
        // Day counts are the only thing that drifts on its own, so an hourly
        // look keeps them honest without waking the widget for nothing.
        let next = now.addingTimeInterval(60 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - View

struct UseNextWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var entry: UseNextEntry

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumLayout
            } else {
                smallLayout
            }
        }
        .containerBackground(for: .widget) {
            ZStack {
                Color(uiColor: .systemBackground)
                Color.teal.opacity(0.07)
            }
        }
    }

    // MARK: Small

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            if entry.dishes.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entry.dishes) { dish in
                        smallRow(dish)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func smallRow(_ dish: UseNextDish) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(dish.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 3) {
                Text(dish.location)
                Text("·")
                Text(daysText(for: dish))
            }
            .font(.system(size: 10, weight: .regular))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    // MARK: Medium

    private var mediumLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if entry.dishes.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 6) {
                    ForEach(entry.dishes) { dish in
                        mediumRow(dish)
                    }
                }
                .padding(.top, 9)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func mediumRow(_ dish: UseNextDish) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(dish.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(dish.location)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(daysText(for: dish))
                .font(.caption.weight(.medium))
                .foregroundStyle(.teal)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.teal.opacity(0.12)))
                .layoutPriority(1)
        }
    }

    // MARK: Shared pieces

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: "snowflake")
                .font(.system(size: 11, weight: .semibold))
            Text("Use next")
                .font(.caption.weight(.semibold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(.teal)
    }

    private var emptyState: some View {
        VStack(spacing: 5) {
            Image(systemName: "snowflake")
                .font(.system(size: 18, weight: .light))
            Text("Freezer is empty")
                .font(.footnote.weight(.medium))
        }
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }

    private func daysText(for dish: UseNextDish) -> String {
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: dish.dateFrozen)
        let to = calendar.startOfDay(for: entry.date)
        let days = max(0, calendar.dateComponents([.day], from: from, to: to).day ?? 0)
        switch days {
        case 0: return "Today"
        case 1: return "1 day"
        default: return "\(days) days"
        }
    }
}

// MARK: - Widget

struct UseNextWidget: Widget {
    let kind: String = "com.organizationName.Untitled12.untitled12widgetextension.widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: UseNextProvider()) { entry in
            UseNextWidgetView(entry: entry)
        }
        .configurationDisplayName("Use next")
        .description("The three dishes to eat next, with their freezer spot and how long each has waited.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct Untitled12WidgetExtensionBundle: WidgetBundle {
    var body: some Widget {
        UseNextWidget()
    }
}

#Preview(as: .systemSmall) {
    UseNextWidget()
} timeline: {
    UseNextEntry(date: .now, dishes: SharedFreezer.samples)
    UseNextEntry(date: .now, dishes: [])
}

#Preview(as: .systemMedium) {
    UseNextWidget()
} timeline: {
    UseNextEntry(date: .now, dishes: SharedFreezer.samples)
    UseNextEntry(date: .now, dishes: [])
}
