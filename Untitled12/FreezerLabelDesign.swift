//
//  FreezerLabelDesign.swift
//  Untitled12
//
//  The printable freezer label. It is drawn with UIKit so the on-screen
//  preview and the generated PDF are the very same picture.
//

import SwiftUI
import UIKit

// MARK: - Design

enum LabelDesign {
    /// A 5 × 3.5 inch index card, in points.
    static let size = CGSize(width: 360, height: 252)
    static var aspectRatio: CGFloat { size.width / size.height }

    static let paper = UIColor(red: 1.0, green: 0.996, blue: 0.982, alpha: 1)
    static let ink = UIColor(red: 0.11, green: 0.13, blue: 0.15, alpha: 1)
    static let inkSoft = UIColor(red: 0.42, green: 0.46, blue: 0.49, alpha: 1)
    static let accent = UIColor(red: 0.02, green: 0.52, blue: 0.55, alpha: 1)

    private static let markerFont = UIFont.systemFont(ofSize: 9, weight: .bold)
    private static let blockFont = UIFont.systemFont(ofSize: 8, weight: .bold)

    private static let handwritingName: String? = {
        let candidates = ["BradleyHandITCTT-Bold", "Noteworthy-Bold", "MarkerFelt-Wide", "ChalkboardSE-Bold"]
        return candidates.first { UIFont(name: $0, size: 12) != nil }
    }()

    /// The hand-written face used for the meal name and the data values.
    static func handFont(_ size: CGFloat) -> UIFont {
        if let handwritingName, let font = UIFont(name: handwritingName, size: size) {
            return font
        }
        return .systemFont(ofSize: size, weight: .bold)
    }

    static func frozenDateText(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    // MARK: Drawing

    /// Draws a complete label, paper included, into `rect`.
    static func draw(_ item: FreezerItem, in rect: CGRect) {
        paper.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: 18).fill()
        drawContent(item, in: rect)
    }

    /// Draws everything on top of the paper, so a view can supply its own fill.
    static func drawContent(_ item: FreezerItem, in rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }

        context.saveGState()
        context.setLineWidth(1)
        context.setStrokeColor(ink.withAlphaComponent(0.10).cgColor)
        context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 18).cgPath)
        context.strokePath()

        context.setLineWidth(1.2)
        context.setStrokeColor(accent.withAlphaComponent(0.30).cgColor)
        context.setLineDash(phase: 0, lengths: [5, 4])
        context.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 9, dy: 9), cornerRadius: 13).cgPath)
        context.strokePath()
        context.restoreGState()

        let content = rect.insetBy(dx: 26, dy: 24)
        let topBand = CGRect(x: content.minX, y: content.minY, width: content.width, height: 24)
        drawTopRow(item, in: topBand)

        let dividerY = content.maxY - 54
        let nameTop = topBand.maxY + 14
        let nameHeight = max(30, dividerY - 14 - nameTop)
        drawName(
            item.name.isEmpty ? "Unnamed dish" : item.name,
            in: CGRect(x: content.minX, y: nameTop, width: content.width, height: nameHeight)
        )

        drawDivider(from: content.minX, to: content.maxX, y: dividerY)

        let blocksTop = dividerY + 13
        let gap: CGFloat = 18
        let columnWidth = (content.width - gap) / 2
        drawBlock(
            title: "FROZEN",
            value: frozenDateText(item.dateFrozen),
            in: CGRect(x: content.minX, y: blocksTop, width: columnWidth, height: 44)
        )
        drawBlock(
            title: "PORTIONS",
            value: "\(max(item.portions, 0))",
            in: CGRect(x: content.minX + columnWidth + gap, y: blocksTop, width: columnWidth, height: 44)
        )
    }

    private static func drawTopRow(_ item: FreezerItem, in band: CGRect) {
        // Marker heading.
        let marker = "FREEZER LABEL" as NSString
        let markerAttributes: [NSAttributedString.Key: Any] = [
            .font: markerFont,
            .foregroundColor: accent,
            .kern: 1.8
        ]
        let markerSize = marker.size(withAttributes: markerAttributes)
        let flairSide: CGFloat = 11
        drawSnowflake(
            in: CGRect(x: band.minX, y: band.midY - flairSide / 2, width: flairSide, height: flairSide),
            color: accent
        )
        marker.draw(
            at: CGPoint(x: band.minX + flairSide + 6, y: band.midY - markerSize.height / 2),
            withAttributes: markerAttributes
        )

        // Location tag.
        let locationText = (item.location.isEmpty ? "Freezer" : item.location).uppercased() as NSString
        let locationAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .bold),
            .foregroundColor: accent,
            .kern: 1.1
        ]
        let measured = locationText.size(withAttributes: locationAttributes)
        let padding: CGFloat = 10
        let iconSide: CGFloat = 11
        let gap: CGFloat = 5
        let tagWidth = min(measured.width + padding * 2 + iconSide + gap, band.width * 0.56)
        let tag = CGRect(x: band.maxX - tagWidth, y: band.minY, width: tagWidth, height: band.height)

        accent.withAlphaComponent(0.12).setFill()
        UIBezierPath(roundedRect: tag, cornerRadius: band.height / 2).fill()

        drawSnowflake(
            in: CGRect(x: tag.minX + padding, y: tag.midY - iconSide / 2, width: iconSide, height: iconSide),
            color: accent
        )

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        var textAttributes = locationAttributes
        textAttributes[.paragraphStyle] = paragraph
        let textX = tag.minX + padding + iconSide + gap
        let textWidth = max(0, tag.maxX - padding - textX)
        if textWidth > 0 {
            locationText.draw(
                in: CGRect(x: textX, y: tag.midY - measured.height / 2, width: textWidth, height: measured.height),
                withAttributes: textAttributes
            )
        }
    }

    private static func drawName(_ name: String, in rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping

        var fontSize: CGFloat = 52
        var chosenSize: CGFloat = 20
        var measured = CGSize(width: rect.width, height: rect.height)

        while fontSize >= 20 {
            let font = handFont(fontSize)
            paragraph.lineSpacing = fontSize * 0.04
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph]
            let size = (name as NSString).boundingRect(
                with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            ).size
            measured = size
            chosenSize = fontSize
            let lineCount = max(1, Int((size.height / font.lineHeight).rounded()))
            if size.height <= rect.height && lineCount <= 2 && size.width <= rect.width + 1 {
                break
            }
            fontSize -= 2
        }

        let font = handFont(chosenSize)
        paragraph.lineSpacing = chosenSize * 0.04
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraph,
            .foregroundColor: ink
        ]
        let textRect = CGRect(
            x: rect.minX,
            y: rect.midY - measured.height / 2,
            width: rect.width,
            height: max(measured.height, font.lineHeight)
        )

        context.saveGState()
        context.clip(to: rect)
        (name as NSString).draw(in: textRect, withAttributes: attributes)
        context.restoreGState()
    }

    private static func drawBlock(title: String, value: String, in rect: CGRect) {
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: blockFont,
            .foregroundColor: inkSoft,
            .kern: 1.5
        ]
        (title as NSString).draw(at: CGPoint(x: rect.minX, y: rect.minY), withAttributes: titleAttributes)

        var fontSize: CGFloat = 24
        var valueWidth = (value as NSString).size(withAttributes: [.font: handFont(fontSize)]).width
        while valueWidth > rect.width && fontSize > 14 {
            fontSize -= 1
            valueWidth = (value as NSString).size(withAttributes: [.font: handFont(fontSize)]).width
        }

        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: handFont(fontSize),
            .foregroundColor: ink
        ]
        (value as NSString).draw(at: CGPoint(x: rect.minX, y: rect.minY + 11), withAttributes: valueAttributes)
    }

    private static func drawDivider(from minX: CGFloat, to maxX: CGFloat, y: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.setStrokeColor(ink.withAlphaComponent(0.16).cgColor)
        context.setLineWidth(1)
        context.setLineDash(phase: 0, lengths: [2.5, 3.5])
        context.move(to: CGPoint(x: minX, y: y))
        context.addLine(to: CGPoint(x: maxX, y: y))
        context.strokePath()
        context.restoreGState()
    }

    private static func drawSnowflake(in rect: CGRect, color: UIColor) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(max(1, rect.width / 9))
        context.setLineCap(.round)
        for index in 0..<3 {
            let angle = CGFloat.pi * CGFloat(index) / 3
            let dx = cos(angle) * radius
            let dy = sin(angle) * radius
            context.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
            context.addLine(to: CGPoint(x: center.x + dx, y: center.y + dy))
        }
        context.strokePath()
        context.restoreGState()
    }
}

// MARK: - Preview card

/// The label as a UIKit view, so the preview in the app matches the print.
final class FreezerLabelCardUIView: UIView {
    var item: FreezerItem? {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    override func draw(_ rect: CGRect) {
        guard let item, let context = UIGraphicsGetCurrentContext() else { return }
        let bleed: CGFloat = 12
        let available = bounds.insetBy(dx: bleed, dy: bleed)
        guard available.width > 1, available.height > 1 else { return }

        let scale = min(available.width / LabelDesign.size.width, available.height / LabelDesign.size.height)
        let cardSize = CGSize(width: LabelDesign.size.width * scale, height: LabelDesign.size.height * scale)
        let card = CGRect(
            x: available.midX - cardSize.width / 2,
            y: available.midY - cardSize.height / 2,
            width: cardSize.width,
            height: cardSize.height
        )

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: 4),
            blur: 10,
            color: UIColor.black.withAlphaComponent(0.16).cgColor
        )
        context.setFillColor(LabelDesign.paper.cgColor)
        context.addPath(UIBezierPath(roundedRect: card, cornerRadius: 18 * scale).cgPath)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.translateBy(x: card.minX, y: card.minY)
        context.scaleBy(x: scale, y: scale)
        LabelDesign.drawContent(item, in: CGRect(origin: .zero, size: LabelDesign.size))
        context.restoreGState()
    }
}

struct LabelCardView: UIViewRepresentable {
    let item: FreezerItem

    func makeUIView(context: Context) -> FreezerLabelCardUIView {
        let view = FreezerLabelCardUIView()
        view.item = item
        return view
    }

    func updateUIView(_ view: FreezerLabelCardUIView, context: Context) {
        if view.item != item {
            view.item = item
        }
    }
}

// MARK: - PDF

enum LabelPDF {
    /// One label per page, each page exactly the size of the label.
    static func data(for items: [FreezerItem]) -> Data {
        let bounds = CGRect(origin: .zero, size: LabelDesign.size)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: items.count == 1 ? "Freezer label" : "Freezer labels",
            kCGPDFContextCreator as String: "Freezer"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        return renderer.pdfData { context in
            for item in items {
                context.beginPage()
                UIGraphicsPushContext(context.cgContext)
                LabelDesign.draw(item, in: bounds)
                UIGraphicsPopContext()
            }
        }
    }

    static func fileName(for items: [FreezerItem]) -> String {
        if items.count == 1 {
            let name = items[0].name.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(safeFileName(name.isEmpty ? "Freezer label" : name)) label.pdf"
        }
        return "Freezer labels (\(items.count)).pdf"
    }

    static func writeTemporarily(_ data: Data, name: String) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("FreezerLabels", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private static func safeFileName(_ text: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = text.components(separatedBy: illegal).joined(separator: "-")
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Freezer label" : trimmed
    }
}

// MARK: - Printing

enum LabelPrinter {
    /// Presents the system print sheet. Returns false when AirPrint cannot be reached.
    @discardableResult
    static func printPDF(_ data: Data, jobName: String) -> Bool {
        guard UIPrintInteractionController.isPrintingAvailable,
              let host = topViewController() else {
            return false
        }

        let info = UIPrintInfo.printInfo()
        info.jobName = jobName
        info.outputType = .general
        info.orientation = .landscape

        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = data
        controller.present(from: host.view.bounds, in: host.view, animated: true, completionHandler: nil)
        return true
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }

    private static func topViewController(_ base: UIViewController? = nil) -> UIViewController? {
        let root = base ?? keyWindow?.rootViewController
        if let nav = root as? UINavigationController {
            return topViewController(nav.visibleViewController)
        }
        if let tab = root as? UITabBarController, let selected = tab.selectedViewController {
            return topViewController(selected)
        }
        if let presented = root?.presentedViewController {
            return topViewController(presented)
        }
        return root
    }
}

// MARK: - Label request

/// Identifies one label sheet: a single dish, or a batch of them.
struct LabelRequest: Identifiable {
    let id = UUID()
    let items: [FreezerItem]
}
