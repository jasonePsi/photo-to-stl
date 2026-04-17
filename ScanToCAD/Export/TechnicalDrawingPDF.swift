import Foundation
import UIKit
import PDFKit

enum TechnicalDrawingPDF {
    /// Layout: A4 landscape.
    /// Three views arranged in standard third-angle projection:
    ///   [ top    ] [         ]
    ///   [ front  ] [ side    ]
    /// Title block at the bottom.
    static func write(scan: Scan, views: OrthographicViews, to url: URL) throws {
        let pageSize = CGSize(width: 842, height: 595)  // A4 landscape @ 72dpi
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))

        let data = renderer.pdfData { context in
            context.beginPage()
            draw(scan: scan, views: views, in: CGRect(origin: .zero, size: pageSize))
        }

        try data.write(to: url, options: .atomic)
    }

    private static func draw(scan: Scan, views: OrthographicViews, in rect: CGRect) {
        let margin: CGFloat = 32
        let titleBlockHeight: CGFloat = 80
        let drawingArea = rect.insetBy(dx: margin, dy: margin)
            .divided(atDistance: titleBlockHeight, from: .maxYEdge)

        drawBorder(rect: rect.insetBy(dx: margin / 2, dy: margin / 2))
        drawViews(views: views, in: drawingArea.remainder)
        drawTitleBlock(scan: scan, extents: views.extentsMeters, in: drawingArea.slice)
    }

    private static func drawBorder(rect: CGRect) {
        let path = UIBezierPath(rect: rect)
        UIColor.black.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private static func drawViews(views: OrthographicViews, in area: CGRect) {
        let padded = area.insetBy(dx: 8, dy: 8)
        // Split horizontally: left column holds top+front, right column holds side.
        let columns = padded.divided(atDistance: padded.width * 0.55, from: .minXEdge)
        let left = columns.slice
        let right = columns.remainder

        let rows = left.divided(atDistance: left.height / 2, from: .minYEdge)
        let topRow = rows.slice
        let frontRow = rows.remainder

        drawView(image: views.top, label: "TOP", in: topRow,
                 widthMeters: views.extentsMeters.x, heightMeters: views.extentsMeters.z)
        drawView(image: views.front, label: "FRONT", in: frontRow,
                 widthMeters: views.extentsMeters.x, heightMeters: views.extentsMeters.y)

        let sideSlice = right.divided(atDistance: right.height / 2, from: .minYEdge).remainder
        drawView(image: views.side, label: "SIDE", in: sideSlice,
                 widthMeters: views.extentsMeters.z, heightMeters: views.extentsMeters.y)
    }

    private static func drawView(image: UIImage, label: String, in rect: CGRect,
                                 widthMeters: Float, heightMeters: Float) {
        let labelHeight: CGFloat = 16
        let dimBand: CGFloat = 24
        let imageArea = rect.insetBy(dx: dimBand, dy: 0)
            .divided(atDistance: labelHeight, from: .minYEdge).remainder
            .divided(atDistance: dimBand, from: .maxYEdge).remainder

        // Compute image fit inside imageArea preserving aspect.
        let imageAspect = image.size.width / image.size.height
        let targetAspect = imageArea.width / imageArea.height
        let fit: CGRect
        if imageAspect > targetAspect {
            let h = imageArea.width / imageAspect
            fit = CGRect(x: imageArea.minX,
                         y: imageArea.midY - h / 2,
                         width: imageArea.width, height: h)
        } else {
            let w = imageArea.height * imageAspect
            fit = CGRect(x: imageArea.midX - w / 2,
                         y: imageArea.minY,
                         width: w, height: imageArea.height)
        }

        image.draw(in: fit)

        // Border around the view
        UIColor.black.setStroke()
        let border = UIBezierPath(rect: fit.insetBy(dx: -2, dy: -2))
        border.lineWidth = 0.5
        border.stroke()

        // Label
        let labelRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: labelHeight)
        drawText(label, in: labelRect, font: .boldSystemFont(ofSize: 10), alignment: .left)

        // Dimensions
        let widthMM = widthMeters * 1000
        let heightMM = heightMeters * 1000
        drawHorizontalDim(value: widthMM,
                          from: CGPoint(x: fit.minX, y: fit.maxY + 4),
                          to: CGPoint(x: fit.maxX, y: fit.maxY + 4))
        drawVerticalDim(value: heightMM,
                        from: CGPoint(x: fit.minX - 4, y: fit.maxY),
                        to: CGPoint(x: fit.minX - 4, y: fit.minY))
    }

    private static func drawHorizontalDim(value: Float, from: CGPoint, to: CGPoint) {
        let path = UIBezierPath()
        path.move(to: from)
        path.addLine(to: to)
        UIColor.black.setStroke()
        path.lineWidth = 0.4
        path.stroke()
        drawArrow(at: from, angle: .pi)
        drawArrow(at: to, angle: 0)
        let mid = CGPoint(x: (from.x + to.x) / 2, y: from.y + 8)
        drawText(String(format: "%.1f mm", value),
                 in: CGRect(x: mid.x - 50, y: mid.y, width: 100, height: 12),
                 font: .systemFont(ofSize: 8),
                 alignment: .center)
    }

    private static func drawVerticalDim(value: Float, from: CGPoint, to: CGPoint) {
        let path = UIBezierPath()
        path.move(to: from)
        path.addLine(to: to)
        UIColor.black.setStroke()
        path.lineWidth = 0.4
        path.stroke()
        drawArrow(at: from, angle: .pi / 2)
        drawArrow(at: to, angle: -.pi / 2)
        let mid = CGPoint(x: from.x - 30, y: (from.y + to.y) / 2 - 4)
        drawText(String(format: "%.1f mm", value),
                 in: CGRect(x: mid.x, y: mid.y, width: 28, height: 12),
                 font: .systemFont(ofSize: 8),
                 alignment: .right)
    }

    private static func drawArrow(at point: CGPoint, angle: CGFloat) {
        let length: CGFloat = 4
        let path = UIBezierPath()
        path.move(to: point)
        path.addLine(to: CGPoint(x: point.x + cos(angle + 0.3) * length,
                                 y: point.y + sin(angle + 0.3) * length))
        path.addLine(to: CGPoint(x: point.x + cos(angle - 0.3) * length,
                                 y: point.y + sin(angle - 0.3) * length))
        path.close()
        UIColor.black.setFill()
        path.fill()
    }

    private static func drawTitleBlock(scan: Scan, extents: SIMD3<Float>, in rect: CGRect) {
        let path = UIBezierPath(rect: rect)
        UIColor.black.setStroke()
        path.lineWidth = 0.6
        path.stroke()

        let columns = 4
        let columnWidth = rect.width / CGFloat(columns)
        for i in 1..<columns {
            let x = rect.minX + CGFloat(i) * columnWidth
            let line = UIBezierPath()
            line.move(to: CGPoint(x: x, y: rect.minY))
            line.addLine(to: CGPoint(x: x, y: rect.maxY))
            line.lineWidth = 0.4
            line.stroke()
        }

        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        fmt.timeStyle = .short

        let cells: [(String, String)] = [
            ("NAME", scan.name),
            ("DATE", fmt.string(from: scan.createdAt)),
            ("DIMENSIONS (W×H×D)", String(format: "%.1f × %.1f × %.1f mm",
                                          extents.x * 1000, extents.y * 1000, extents.z * 1000)),
            ("DRAWN BY", "ScanToCAD · 3rd angle projection")
        ]

        for (index, cell) in cells.enumerated() {
            let cellRect = CGRect(x: rect.minX + CGFloat(index) * columnWidth,
                                  y: rect.minY,
                                  width: columnWidth,
                                  height: rect.height).insetBy(dx: 6, dy: 6)
            drawText(cell.0, in: CGRect(x: cellRect.minX, y: cellRect.minY, width: cellRect.width, height: 10),
                     font: .systemFont(ofSize: 7, weight: .semibold), alignment: .left, color: .darkGray)
            drawText(cell.1, in: CGRect(x: cellRect.minX,
                                        y: cellRect.minY + 12,
                                        width: cellRect.width,
                                        height: cellRect.height - 12),
                     font: .systemFont(ofSize: 11), alignment: .left)
        }
    }

    private static func drawText(_ text: String,
                                 in rect: CGRect,
                                 font: UIFont,
                                 alignment: NSTextAlignment,
                                 color: UIColor = .black) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        text.draw(in: rect, withAttributes: attrs)
    }
}
