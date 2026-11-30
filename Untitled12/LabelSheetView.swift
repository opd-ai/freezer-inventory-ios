//
//  LabelSheetView.swift
//  Untitled12
//
//  The label sheet: a preview of the printed card, with share and print.
//

import SwiftUI

struct LabelSheetView: View {
    let items: [FreezerItem]

    @Environment(\.dismiss) private var dismiss
    @State private var pdfData: Data?
    @State private var pdfURL: URL?
    @State private var showPrintUnavailable = false

    private var jobName: String {
        guard items.count == 1 else { return "Freezer labels" }
        let name = items[0].name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Freezer label" : name
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let first = items.first {
                        LabelCardView(item: first)
                            .aspectRatio(LabelDesign.aspectRatio, contentMode: .fit)
                            .frame(maxWidth: .infinity)
                    }

                    if items.count > 1 {
                        batchStrip
                    }

                    hint
                    actions
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(items.count == 1 ? "Label" : "\(items.count) labels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .alert("Printing unavailable", isPresented: $showPrintUnavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("This device can't reach AirPrint right now. Share the PDF and print it from another app.")
            }
            .onAppear(perform: makePDF)
        }
        .tint(.teal)
    }

    // MARK: - Sections

    private var batchStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("One page per label")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items) { item in
                        LabelCardView(item: item)
                            .aspectRatio(LabelDesign.aspectRatio, contentMode: .fit)
                            .frame(width: 168)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var hint: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "pencil.line")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.teal)
            Text("Print it, or copy these details onto a marker label.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let pdfURL {
                ShareLink(item: pdfURL) {
                    Label("Share PDF", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }

            Button {
                printLabels()
            } label: {
                Label("Print", systemImage: "printer")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(pdfData == nil || items.isEmpty)
        }
    }

    // MARK: - Actions

    private func makePDF() {
        guard pdfData == nil, !items.isEmpty else { return }
        let data = LabelPDF.data(for: items)
        pdfData = data
        pdfURL = LabelPDF.writeTemporarily(data, name: LabelPDF.fileName(for: items))
    }

    private func printLabels() {
        guard let pdfData else { return }
        if !LabelPrinter.printPDF(pdfData, jobName: jobName) {
            showPrintUnavailable = true
        }
    }
}

#Preview {
    LabelSheetView(items: [
        FreezerItem(name: "Lasagna", dateFrozen: Date(), portions: 3, location: "Top drawer")
    ])
}
