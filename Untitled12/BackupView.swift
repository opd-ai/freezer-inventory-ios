//
//  BackupView.swift
//  Untitled12
//
//  Export the freezer as a spreadsheet or a full backup, and restore from one.
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - Backup file

/// The envelope written to a `.json` backup: the dishes, the freezer spots and
/// a small header so a file can be recognised when it comes back.
struct FreezerBackup: Codable {
    static let formatName = "freezer-backup"
    static let currentVersion = 1

    var format: String
    var version: Int
    var exportedAt: Date
    var locations: [String]
    var items: [FreezerItem]

    init(locations: [String], items: [FreezerItem], exportedAt: Date = Date()) {
        self.format = FreezerBackup.formatName
        self.version = FreezerBackup.currentVersion
        self.exportedAt = exportedAt
        self.locations = locations
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decodeIfPresent(String.self, forKey: .format) ?? ""
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        exportedAt = try container.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        locations = try container.decodeIfPresent([String].self, forKey: .locations) ?? []
        items = try container.decodeIfPresent([FreezerItem].self, forKey: .items) ?? []
    }
}

enum BackupError: LocalizedError {
    case unreadable
    case notABackup

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "That file couldn't be opened. Try picking it again from Files."
        case .notABackup:
            return "That file isn't a Freezer backup. Pick a JSON backup you exported from this app."
        }
    }
}

// MARK: - Making the files

enum BackupFiles {
    private static let folderName = "Freezer backups"

    /// "Freezer inventory 2025-06-01" — the date keeps a few backups apart.
    static func fileNameBase(at date: Date = Date()) -> String {
        "Freezer inventory \(dayString(date))"
    }

    /// The whole inventory as a spreadsheet: one row per dish, oldest frozen first.
    static func csvData(for inventory: FreezerInventory, generatedAt: Date = Date()) -> Data {
        let headers = ["Meal", "Date frozen", "Portions", "Freezer spot", "Days in freezer", "Added to app", "Last activity", "Note"]
        var rows = [headers.map(csvField).joined(separator: ",")]

        let ordered = inventory.items.sorted {
            if $0.dateFrozen != $1.dateFrozen { return $0.dateFrozen < $1.dateFrozen }
            return $0.createdAt < $1.createdAt
        }

        for item in ordered {
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let days = max(0, Calendar.current.dateComponents([.day], from: item.dateFrozen, to: generatedAt).day ?? 0)
            let last = item.activityTrail.first.map { "\($0.text) — \(dayString($0.date))" } ?? ""
            // A note can run over several lines; the cell keeps them on one.
            let note = item.note
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let columns = [
                name.isEmpty ? "Unnamed dish" : name,
                dayString(item.dateFrozen),
                "\(item.portions)",
                item.location,
                "\(days)",
                dayString(item.createdAt),
                last,
                note
            ]
            rows.append(columns.map(csvField).joined(separator: ","))
        }

        // A byte-order mark so spreadsheets open the accents correctly.
        let text = "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
        return Data(text.utf8)
    }

    /// Everything, activity trail included, so a backup can restore it all.
    static func jsonData(for inventory: FreezerInventory, generatedAt: Date = Date()) throws -> Data {
        let backup = FreezerBackup(locations: inventory.locations, items: inventory.items, exportedAt: generatedAt)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(backup)
    }

    /// Reads a backup, or says plainly why it can't.
    static func decode(_ data: Data) throws -> FreezerBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let backup = try? decoder.decode(FreezerBackup.self, from: data) {
            return try validate(backup)
        }
        // Older or hand-made files may use the default date representation.
        if let backup = try? JSONDecoder().decode(FreezerBackup.self, from: data) {
            return try validate(backup)
        }
        throw BackupError.notABackup
    }

    static func write(_ data: Data, name: String) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(folderName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: Helpers

    private static func validate(_ backup: FreezerBackup) throws -> FreezerBackup {
        if !backup.format.isEmpty && backup.format != FreezerBackup.formatName {
            throw BackupError.notABackup
        }
        if backup.format.isEmpty && backup.items.isEmpty && backup.locations.isEmpty {
            throw BackupError.notABackup
        }
        var cleaned = backup
        // A dish with no portions left has nothing to restore.
        cleaned.items = backup.items.filter { $0.portions > 0 }
        return cleaned
    }

    private static func csvField(_ value: String) -> String {
        let needsQuoting = value.contains(",") || value.contains("\"")
            || value.contains("\n") || value.contains("\r")
        guard needsQuoting else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

// MARK: - Sheet

struct BackupSheet: View {
    @ObservedObject var store: FreezerStore
    @Environment(\.dismiss) private var dismiss

    @State private var csvURL: URL?
    @State private var jsonURL: URL?
    @State private var showingImporter = false
    @State private var pendingBackup: FreezerBackup?
    @State private var confirmImport = false
    @State private var alert: BackupAlert?
    @State private var pulse = 0

    private var dishCount: Int { store.inventory.items.count }
    private var totalPortions: Int { store.inventory.items.reduce(0) { $0 + $1.portions } }
    private var spotCount: Int { Set(store.inventory.items.map(\.location)).count }
    private var isEmpty: Bool { dishCount == 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    summaryCard
                    exportSection
                    importSection
                    privacyNote
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { (result: Result<URL, Error>) in
                handleImport(result)
            }
            .confirmationDialog(
                "Bring these dishes back?",
                isPresented: $confirmImport,
                titleVisibility: .visible
            ) {
                Button("Merge with what's there") { applyPendingImport(merge: true) }
                Button("Replace everything", role: .destructive) { applyPendingImport(merge: false) }
                Button("Cancel", role: .cancel) { pendingBackup = nil }
            } message: {
                Text(importPrompt)
            }
            .alert(alert?.title ?? "", isPresented: isShowingAlert) {
                Button("OK", role: .cancel) { alert = nil }
            } message: {
                Text(alert?.message ?? "")
            }
            .sensoryFeedback(.success, trigger: pulse)
            .onAppear(perform: prepareFiles)
            .onChange(of: store.inventory.items) { _, _ in
                prepareFiles()
            }
        }
        .tint(.teal)
    }

    // MARK: - Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.teal.opacity(0.12))
                        .frame(width: 50, height: 50)
                    Image(systemName: "shippingbox")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.teal)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(isEmpty ? "Nothing to back up yet" : "\(dishCount) dish\(dishCount == 1 ? "" : "es")")
                        .font(.title3.weight(.semibold))
                    Text(isEmpty
                         ? "Add a dish and it's ready to export."
                         : "\(totalPortions) portion\(totalPortions == 1 ? "" : "s") · \(spotCount) freezer spot\(spotCount == 1 ? "" : "s")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            Text("Take your freezer with you — as a spreadsheet, or as a backup you can bring back at any time.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    // MARK: - Export

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Export")

            VStack(spacing: 0) {
                shareRow(
                    url: csvURL,
                    icon: "tablecells",
                    title: "Share a CSV file",
                    detail: "One row per dish: meal, frozen date, portions and freezer spot."
                )
                Divider()
                    .padding(.leading, 64)
                shareRow(
                    url: jsonURL,
                    icon: "archivebox",
                    title: "Share a JSON backup",
                    detail: "Everything, including the activity trail — this is the file to restore from."
                )
            }
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    @ViewBuilder
    private func shareRow(url: URL?, icon: String, title: String, detail: String) -> some View {
        if let url, !isEmpty {
            ShareLink(item: url) {
                actionRow(
                    icon: icon,
                    title: title,
                    detail: detail,
                    file: url.lastPathComponent,
                    trailing: "square.and.arrow.up"
                )
            }
            .buttonStyle(.plain)
        } else {
            actionRow(
                icon: icon,
                title: title,
                detail: isEmpty ? "Nothing in the freezer to export yet." : detail,
                file: nil,
                trailing: "square.and.arrow.up"
            )
            .opacity(0.45)
        }
    }

    // MARK: - Import

    private var importSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Restore")

            Button {
                showingImporter = true
            } label: {
                actionRow(
                    icon: "tray.and.arrow.down",
                    title: "Import a JSON backup…",
                    detail: "Merge it with your freezer, or replace everything with it.",
                    file: nil,
                    trailing: "chevron.right"
                )
            }
            .buttonStyle(.plain)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text("CSV files are for reading in a spreadsheet. Only a JSON backup can be imported.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Privacy note

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.teal)
            Text("Backups are saved wherever you save them — in Files, iCloud Drive or another app. They never leave this device unless you share them.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    // MARK: - Pieces

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.horizontal, 4)
    }

    private func actionRow(icon: String, title: String, detail: String, file: String?, trailing: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.teal)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.teal.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let file {
                    Text(file)
                        .font(.caption2)
                        .monospaced()
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            Image(systemName: trailing)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
    }

    private var isShowingAlert: Binding<Bool> {
        Binding(
            get: { alert != nil },
            set: { newValue in
                if !newValue { alert = nil }
            }
        )
    }

    private var importPrompt: String {
        guard let pending = pendingBackup else { return "" }
        let count = pending.items.count
        let dishes = count == 1 ? "1 dish" : "\(count) dishes"
        if isEmpty {
            return "The backup holds \(dishes). Your freezer is empty, so this simply restores them."
        }
        return "The backup holds \(dishes). Merging keeps what you have and adds the new dishes; replacing wipes your current freezer first."
    }

    // MARK: - Work

    private func prepareFiles() {
        let inventory = store.inventory
        let now = Date()
        let base = BackupFiles.fileNameBase(at: now)
        csvURL = BackupFiles.write(BackupFiles.csvData(for: inventory, generatedAt: now), name: "\(base).csv")
        if let json = try? BackupFiles.jsonData(for: inventory, generatedAt: now) {
            jsonURL = BackupFiles.write(json, name: "\(base).json")
        } else {
            jsonURL = nil
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            if case .failure(let error) = result, !isCancellation(error) {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                alert = BackupAlert(title: "Couldn't import", message: message)
            }
            return
        }

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try Data(contentsOf: url)
            let backup = try BackupFiles.decode(data)
            pendingBackup = backup
            confirmImport = true
        } catch {
            let message = (error as? LocalizedError)?.errorDescription
                ?? BackupError.unreadable.errorDescription
                ?? "That file couldn't be read."
            alert = BackupAlert(title: "Couldn't import", message: message)
        }
    }

    private func applyPendingImport(merge: Bool) {
        guard let backup = pendingBackup else { return }
        let added = store.applyBackup(items: backup.items, locations: backup.locations, merge: merge)
        pendingBackup = nil
        pulse += 1

        let total = store.inventory.items.count
        if merge && added == 0 {
            alert = BackupAlert(
                title: "Nothing new to add",
                message: "Every dish in that backup is already in your freezer."
            )
            return
        }

        let dishes = added == 1 ? "1 dish" : "\(added) dishes"
        alert = BackupAlert(
            title: merge ? "Backup merged" : "Freezer restored",
            message: "\(merge ? "Merged" : "Restored") \(dishes) from the backup. Your freezer now holds \(total)."
        )
    }

    private func isCancellation(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.code == NSUserCancelledError
    }
}

private struct BackupAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

#Preview {
    BackupSheet(store: FreezerStore())
}
