//
//  MonthInReviewView.swift
//  Untitled12
//
//  The last 30 days at a glance: how much went in, how much came out, the
//  dishes eaten soonest and the two still waiting longest.
//

import SwiftUI
import Charts

// MARK: - Summary

struct MonthInReview {
    /// One bar in the chart, covering a few days of the window.
    struct Bucket: Identifiable {
        let id: Int
        let label: String
        let frozen: Int
        let taken: Int
    }

    /// A dish and how soon after freezing it was eaten, on average.
    struct FastDish: Identifiable {
        let id: String
        let name: String
        let days: Double
        let portions: Int
    }

    /// A dish still in the freezer, with where it sits and how long it has waited.
    struct WaitingDish: Identifiable {
        let id: UUID
        let name: String
        let location: String
        let days: Int
    }

    /// How far back the summary looks.
    static let windowDays = 30
    /// How many days one bar covers.
    private static let daysPerBucket = 6

    let dishesFrozen: Int
    let portionsTaken: Int
    let buckets: [Bucket]
    let fastest: [FastDish]
    let waiting: [WaitingDish]

    var hasActivity: Bool { dishesFrozen > 0 || portionsTaken > 0 }

    /// `items` are expected oldest-frozen first, as the store keeps them, so
    /// the two longest waiters are the first two.
    init(history: [FreezerHistoryEntry], items: [FreezerItem], now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -(MonthInReview.windowDays - 1), to: today) ?? today
        let windowEnd = calendar.date(byAdding: .day, value: 1, to: today) ?? now

        func dayIndex(for date: Date) -> Int? {
            guard date >= windowStart, date < windowEnd else { return nil }
            let day = calendar.dateComponents([.day], from: windowStart, to: calendar.startOfDay(for: date)).day ?? 0
            return min(max(day, 0), MonthInReview.windowDays - 1)
        }

        let bucketCount = MonthInReview.windowDays / MonthInReview.daysPerBucket

        var frozenIDs = Set<UUID>()
        var frozenIDsByBucket = Array(repeating: Set<UUID>(), count: bucketCount)
        var takenByBucket = Array(repeating: 0, count: bucketCount)
        var portionsTaken = 0
        var eaten: [String: (name: String, waited: [Double], portions: Int)] = [:]

        for entry in history {
            switch entry.kind {
            case .added:
                guard let day = dayIndex(for: entry.date) else { continue }
                let bucket = min(day / MonthInReview.daysPerBucket, bucketCount - 1)
                frozenIDs.insert(entry.dishID)
                frozenIDsByBucket[bucket].insert(entry.dishID)

            case .took(let count):
                guard let day = dayIndex(for: entry.date), count > 0 else { continue }
                let bucket = min(day / MonthInReview.daysPerBucket, bucketCount - 1)
                portionsTaken += count
                takenByBucket[bucket] += count

                let waited = max(0, entry.date.timeIntervalSince(entry.frozenDate) / 86_400)
                let name = entry.dishName
                let key = name.lowercased()
                var tally = eaten[key] ?? (name: name, waited: [Double](), portions: 0)
                tally.waited.append(waited)
                tally.portions += count
                eaten[key] = tally

            case .restocked:
                continue
            }
        }

        let buckets = (0..<bucketCount).map { index -> Bucket in
            let start = calendar.date(byAdding: .day, value: index * MonthInReview.daysPerBucket, to: windowStart) ?? windowStart
            return Bucket(
                id: index,
                label: start.formatted(.dateTime.day().month(.abbreviated)),
                frozen: frozenIDsByBucket[index].count,
                taken: takenByBucket[index]
            )
        }

        let fastest = eaten.values
            .map { tally in
                FastDish(
                    id: tally.name.lowercased(),
                    name: tally.name,
                    days: tally.waited.reduce(0, +) / Double(max(tally.waited.count, 1)),
                    portions: tally.portions
                )
            }
            .sorted {
                if $0.days != $1.days { return $0.days < $1.days }
                if $0.portions != $1.portions { return $0.portions > $1.portions }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            .prefix(3)

        let waiting = items.prefix(2).map { item in
            WaitingDish(
                id: item.id,
                name: item.displayName,
                location: item.location,
                days: max(0, calendar.dateComponents(
                    [.day],
                    from: calendar.startOfDay(for: item.dateFrozen),
                    to: today
                ).day ?? 0)
            )
        }

        self.dishesFrozen = frozenIDs.count
        self.portionsTaken = portionsTaken
        self.buckets = buckets
        self.fastest = Array(fastest)
        self.waiting = Array(waiting)
    }
}

// MARK: - Screen

struct MonthInReviewView: View {
    @ObservedObject var store: FreezerStore
    @Environment(\.dismiss) private var dismiss

    private var review: MonthInReview {
        MonthInReview(history: store.history, items: store.useNextOrder)
    }

    var body: some View {
        NavigationStack {
            List {
                activitySection
                fastestSection
                waitingSection
                noteSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Month in review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(.teal)
    }

    // MARK: - The last 30 days

    private var activitySection: some View {
        Section {
            if review.hasActivity {
                summaryRow
                chartRow
            } else {
                quietCard
            }
        } header: {
            Label("The last 30 days", systemImage: "chart.bar.xaxis")
                .foregroundStyle(.teal)
        } footer: {
            Text("Each bar covers six days, oldest on the left. Every number is counted from the dishes you logged and the portions you took.")
        }
    }

    private var summaryRow: some View {
        HStack(spacing: 12) {
            numberTile(
                value: "\(review.dishesFrozen)",
                label: review.dishesFrozen == 1 ? "dish frozen" : "dishes frozen",
                tint: .teal
            )
            numberTile(
                value: "\(review.portionsTaken)",
                label: review.portionsTaken == 1 ? "portion taken" : "portions taken",
                tint: .amber
            )
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func numberTile(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .accessibilityElement(children: .combine)
    }

    private var chartRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                legend(color: .teal, text: "Frozen")
                legend(color: .amber, text: "Taken")
                Spacer(minLength: 0)
            }

            Chart {
                ForEach(review.buckets) { bucket in
                    BarMark(
                        x: .value("Period", bucket.label),
                        y: .value("Frozen", bucket.frozen)
                    )
                    .cornerRadius(2)
                    .foregroundStyle(Color.teal)
                    .position(by: .value("Kind", "Frozen"))
                }

                ForEach(review.buckets) { bucket in
                    BarMark(
                        x: .value("Period", bucket.label),
                        y: .value("Taken", bucket.taken)
                    )
                    .cornerRadius(2)
                    .foregroundStyle(Color.amber)
                    .position(by: .value("Kind", "Taken"))
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine()
                        .foregroundStyle(Color.secondary.opacity(0.15))
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)
                }
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)
                }
            }
            .frame(height: 132)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 6, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Frozen and taken over the last 30 days")
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var quietCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.teal)
            Text("Nothing to review yet")
                .font(.headline)
            Text("Log a dish or take a portion, and the last 30 days start filling in.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 8)
    }

    // MARK: - Eaten fastest

    private var fastestSection: some View {
        Section {
            if review.fastest.isEmpty {
                Text("No portions taken in the last 30 days yet — take one from Use next and the dishes that go first show up here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(review.fastest.enumerated()), id: \.element.id) { index, dish in
                    fastestRow(dish, rank: index + 1)
                }
            }
        } header: {
            Label("Eaten fastest", systemImage: "bolt")
                .foregroundStyle(.teal)
        } footer: {
            Text("How soon after freezing each dish was eaten, averaged over the portions taken in the last 30 days.")
        }
    }

    private func fastestRow(_ dish: MonthInReview.FastDish, rank: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.teal)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.teal.opacity(0.12)))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(dish.name)
                    .font(.headline)
                Text("\(dish.portions) portion\(dish.portions == 1 ? "" : "s") taken")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(daysChip(dish.days))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.teal.opacity(0.14)))
                .foregroundStyle(.teal)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Waiting longest

    private var waitingSection: some View {
        Section {
            if review.waiting.isEmpty {
                Text("The freezer is empty, so nothing is waiting.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(review.waiting) { dish in
                    waitingRow(dish)
                }
            }
        } header: {
            Label("Waiting longest", systemImage: "hourglass")
                .foregroundStyle(.teal)
        } footer: {
            Text("The two dishes that have been in the freezer longest — they lead the Use next list.")
        }
    }

    private func waitingRow(_ dish: MonthInReview.WaitingDish) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "hourglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.amber)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.amber.opacity(0.14))
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(dish.name)
                    .font(.headline)
                Text(dish.location.isEmpty ? "Freezer" : dish.location)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(waitingChip(dish.days))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.amber.opacity(0.18)))
                .foregroundStyle(Color.amber)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Note

    private var noteSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Portions and dates, not advice", systemImage: "info.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.teal)
                Text("Freezer counts portions and dates — it doesn't judge whether food is still safe to eat. Check your freezer's guidance and use your own judgement.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Copy

    private func daysChip(_ days: Double) -> String {
        let rounded = Int(days.rounded())
        switch rounded {
        case ..<1: return "Same day"
        case 1: return "1 day"
        default: return "\(rounded) days"
        }
    }

    private func waitingChip(_ days: Int) -> String {
        switch days {
        case ..<1: return "Frozen today"
        case 1: return "1 day"
        default: return "\(days) days"
        }
    }
}

#Preview {
    MonthInReviewView(store: FreezerStore())
}
