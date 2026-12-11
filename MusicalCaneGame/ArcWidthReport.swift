//
//  ArcWidthReport.swift
//  MusicalCaneGame
//
//  Exports a student's arc width (sweep distance) data to a PDF for IEP
//  documentation (SS-003). The PDF has a summary page with a session-by-session
//  chart and table, followed by a chart for each session.
//

import UIKit
import SwiftUI
import Charts

// MARK: - Export sheet

/// Lets the user pick a date range, then builds the PDF and opens the share
/// sheet (save to Files, print, email, AirDrop…).
struct ArcWidthExportView: View {
    let studentName: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var sessions: [SessionData] = []
    @State private var exportedFile: ExportedFile?
    @Environment(\.dismiss) private var dismiss

    init(studentName: String, startDate: Date, endDate: Date) {
        self.studentName = studentName
        _startDate = State(initialValue: min(startDate, endDate))
        _endDate = State(initialValue: max(startDate, endDate))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Start date", selection: $startDate, in: ...endDate, displayedComponents: [.date])
                    DatePicker("End date", selection: $endDate, in: startDate..., displayedComponents: [.date])
                } header: {
                    Text("Date range")
                } footer: {
                    Text(summaryText)
                }

                Section {
                    Button("Create PDF") {
                        createPDF()
                    }
                    .disabled(sessions.isEmpty)
                } footer: {
                    Text("The PDF includes a summary graph and table for all sessions in the range, followed by a graph for each session.")
                }
            }
            .navigationTitle("Export Arc Width Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear(perform: loadSessions)
            .onChange(of: startDate) { _, _ in loadSessions() }
            .onChange(of: endDate) { _, _ in loadSessions() }
            .sheet(item: $exportedFile) { file in
                ActivityView(items: [file.url])
            }
        }
    }

    private var summaryText: String {
        let sweeps = sessions.reduce(0) { $0 + $1.sweepDistances.count }
        switch sessions.count {
        case 0: return "\(studentName) has no sessions in this date range."
        case 1: return "1 session with \(sweeps) sweeps for \(studentName)."
        default: return "\(sessions.count) sessions with \(sweeps) sweeps for \(studentName)."
        }
    }

    private var dayRange: (Date, Date) {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: startDate)
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)) ?? endDate
        return (start, end)
    }

    private func loadSessions() {
        let (start, end) = dayRange
        sessions = DBInterface.shared.fetchSessionData(user: studentName, startDate: start, endDate: end)
    }

    private func createPDF() {
        let report = ArcWidthReport(studentName: studentName, startDate: startDate, endDate: endDate, sessions: sessions)
        let data = report.makePDF()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(report.fileName)
        do {
            try data.write(to: url, options: .atomic)
            exportedFile = ExportedFile(url: url)
        } catch {
            print("Could not write PDF: \(error)")
        }
    }
}

private struct ExportedFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        return UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - PDF

@MainActor
struct ArcWidthReport {
    let studentName: String
    let startDate: Date
    let endDate: Date
    let sessions: [SessionData]

    // US Letter, in points.
    private let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
    private let margin: CGFloat = 48
    private var contentWidth: CGFloat { return pageRect.width - 2 * margin }

    static let narrowColor = Color.red
    static let inRangeColor = Color.green
    static let wideColor = Color.blue

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()
    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var fileName: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let safeName = studentName.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
        return "\(safeName) Arc Width \(f.string(from: startDate)) to \(f.string(from: endDate)).pdf"
    }

    private var dateRangeText: String {
        let start = ArcWidthReport.dayFormatter.string(from: startDate)
        let end = ArcWidthReport.dayFormatter.string(from: endDate)
        return start == end ? start : "\(start) – \(end)"
    }

    func makePDF() -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Arc Width Report – \(studentName)",
            kCGPDFContextCreator as String: "Swift Song",
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        return renderer.pdfData { context in
            var page = PageWriter(context: context, pageRect: pageRect, margin: margin)
            page.newPage()
            drawSummary(on: &page)
            drawSessionDetails(on: &page)
        }
    }

    // MARK: Summary

    private func drawSummary(on page: inout PageWriter) {
        page.text("Arc Width Report", font: .boldSystemFont(ofSize: 22))
        page.text("Swift Song", font: .systemFont(ofSize: 12), color: .darkGray, spacingAfter: 14)

        page.keyValue("Student", studentName)
        page.keyValue("Dates", dateRangeText)
        page.keyValue("Created", ArcWidthReport.dateTimeFormatter.string(from: Date()))

        let totalSweeps = sessions.reduce(0) { $0 + $1.sweepDistances.count }
        let totalInRange = sessions.reduce(0) { $0 + $1.inRangeCount }
        page.keyValue("Sessions", "\(sessions.count)")
        page.keyValue("Sweeps", "\(totalSweeps) total, \(totalInRange) in target range (\(percentText(totalInRange, of: totalSweeps)))")
        page.space(14)

        page.text("Session Summary", font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
        page.text("Number of sweeps per session that were too narrow, in the target range, or too wide.",
                  font: .systemFont(ofSize: 10), color: .darkGray, spacingAfter: 6)
        page.image(chartImage(SummaryChart(sessions: sessions), height: 240), height: 240)
        page.space(12)

        drawSummaryTable(on: &page)
    }

    private func drawSummaryTable(on page: inout PageWriter) {
        // Column titles and relative widths.
        let columns: [(String, CGFloat, NSTextAlignment)] = [
            ("#", 0.05, .left), ("Date", 0.27, .left), ("Target (in)", 0.14, .right),
            ("Sweeps", 0.10, .right), ("Too narrow", 0.12, .right), ("In range", 0.10, .right),
            ("Too wide", 0.10, .right), ("% in range", 0.12, .right),
        ]
        let header = columns.map { $0.0 }
        func drawRow(_ values: [String], bold: Bool) {
            page.tableRow(values, widths: columns.map { $0.1 }, alignments: columns.map { $0.2 }, bold: bold)
        }
        drawRow(header, bold: true)
        for (index, session) in sessions.enumerated() {
            if page.remainingHeight < 20 {
                page.newPage()
                drawRow(header, bold: true)
            }
            drawRow([
                "\(index + 1)",
                session.startTime.map { ArcWidthReport.dateTimeFormatter.string(from: $0) } ?? "",
                "\(inches(session.targetDistance)) ± \(inches(session.tolerance))",
                "\(session.sweepDistances.count)",
                "\(session.tooNarrowCount)",
                "\(session.inRangeCount)",
                "\(session.tooWideCount)",
                percentText(session.inRangeCount, of: session.sweepDistances.count),
            ], bold: false)
        }
    }

    // MARK: Per-session pages

    private func drawSessionDetails(on page: inout PageWriter) {
        let chartHeight: CGFloat = 220
        let blockHeight: CGFloat = chartHeight + 60
        page.newPage()
        page.text("Session Details", font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
        page.text("Each dot is one sweep. The shaded band is the target range; the dashed line is the target arc width.",
                  font: .systemFont(ofSize: 10), color: .darkGray, spacingAfter: 10)

        for (index, session) in sessions.enumerated() {
            if page.remainingHeight < blockHeight {
                page.newPage()
            }
            var title = "Session \(index + 1)"
            if let start = session.startTime {
                title += " – \(ArcWidthReport.dateTimeFormatter.string(from: start))"
            }
            if let start = session.startTime, let end = session.endTime {
                let minutes = max(1, Int((end.timeIntervalSince(start) / 60).rounded()))
                title += " (\(minutes) min)"
            }
            page.text(title, font: .boldSystemFont(ofSize: 12), spacingAfter: 2)
            let count = session.sweepDistances.count
            page.text("Target \(inches(session.targetDistance)) ± \(inches(session.tolerance)) in · \(count) sweeps · "
                        + "\(session.tooNarrowCount) too narrow, \(session.inRangeCount) in range, \(session.tooWideCount) too wide "
                        + "(\(percentText(session.inRangeCount, of: count)) in range)",
                      font: .systemFont(ofSize: 10), color: .darkGray, spacingAfter: 4)
            if count == 0 {
                page.text("No sweeps were recorded in this session.", font: .italicSystemFont(ofSize: 10), spacingAfter: 16)
            } else {
                page.image(chartImage(SessionChart(session: session), height: chartHeight), height: chartHeight)
                page.space(16)
            }
        }
    }

    // MARK: Helpers

    private func chartImage<Content: View>(_ chart: Content, height: CGFloat) -> UIImage? {
        let renderer = ImageRenderer(content: chart
            .frame(width: contentWidth, height: height)
            .background(Color.white)
            .environment(\.colorScheme, .light))
        renderer.scale = 3
        return renderer.uiImage
    }

    private func inches(_ value: Float) -> String {
        return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    private func percentText(_ part: Int, of total: Int) -> String {
        guard total > 0 else { return "–" }
        return "\(Int((Double(part) / Double(total) * 100).rounded()))%"
    }
}

/// Lays out content top to bottom across PDF pages.
private struct PageWriter {
    let context: UIGraphicsPDFRendererContext
    let pageRect: CGRect
    let margin: CGFloat
    private(set) var y: CGFloat = 0

    init(context: UIGraphicsPDFRendererContext, pageRect: CGRect, margin: CGFloat) {
        self.context = context
        self.pageRect = pageRect
        self.margin = margin
    }

    var width: CGFloat { return pageRect.width - 2 * margin }
    var remainingHeight: CGFloat { return pageRect.height - margin - y }

    mutating func newPage() {
        context.beginPage()
        y = margin
    }

    mutating func space(_ amount: CGFloat) {
        y += amount
    }

    mutating func text(_ string: String, font: UIFont, color: UIColor = .black, spacingAfter: CGFloat = 2) {
        let attributed = NSAttributedString(string: string, attributes: [
            NSAttributedStringKey.font: font,
            NSAttributedStringKey.foregroundColor: color,
        ])
        let height = ceil(attributed.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                  options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
        if height > remainingHeight { newPage() }
        attributed.draw(with: CGRect(x: margin, y: y, width: width, height: height),
                        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        y += height + spacingAfter
    }

    mutating func keyValue(_ key: String, _ value: String) {
        let attributed = NSMutableAttributedString(string: "\(key): ", attributes: [NSAttributedStringKey.font: UIFont.boldSystemFont(ofSize: 11)])
        attributed.append(NSAttributedString(string: value, attributes: [NSAttributedStringKey.font: UIFont.systemFont(ofSize: 11)]))
        let height = ceil(attributed.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                  options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
        attributed.draw(with: CGRect(x: margin, y: y, width: width, height: height),
                        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        y += height + 3
    }

    mutating func image(_ image: UIImage?, height: CGFloat) {
        guard let image = image else { return }
        if height > remainingHeight { newPage() }
        image.draw(in: CGRect(x: margin, y: y, width: width, height: height))
        y += height
    }

    mutating func tableRow(_ values: [String], widths: [CGFloat], alignments: [NSTextAlignment], bold: Bool) {
        let rowHeight: CGFloat = 16
        let font = bold ? UIFont.boldSystemFont(ofSize: 9) : UIFont.systemFont(ofSize: 9)
        var x = margin
        for (index, value) in values.enumerated() {
            let columnWidth = width * widths[index]
            let style = NSMutableParagraphStyle()
            style.alignment = alignments[index]
            style.lineBreakMode = .byTruncatingTail
            NSAttributedString(string: value, attributes: [
                NSAttributedStringKey.font: font,
                NSAttributedStringKey.paragraphStyle: style,
            ]).draw(in: CGRect(x: x + 2, y: y + 3, width: columnWidth - 4, height: rowHeight - 3))
            x += columnWidth
        }
        // Rule under the row.
        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: y + rowHeight))
        line.addLine(to: CGPoint(x: margin + width, y: y + rowHeight))
        line.lineWidth = bold ? 1 : 0.5
        (bold ? UIColor.darkGray : UIColor.lightGray).setStroke()
        line.stroke()
        y += rowHeight
    }
}

// MARK: - Charts for the PDF

private let categoryScale: KeyValuePairs<String, Color> = [
    "Too narrow": ArcWidthReport.narrowColor,
    "In range": ArcWidthReport.inRangeColor,
    "Too wide": ArcWidthReport.wideColor,
]

/// Stacked bars of too narrow / in range / too wide sweeps for each session.
private struct SummaryChart: View {
    let sessions: [SessionData]

    var body: some View {
        Chart {
            ForEach(Array(sessions.enumerated()), id: \.offset) { index, session in
                let label = "\(index + 1)"
                BarMark(x: .value("Session", label), y: .value("Sweeps", session.tooNarrowCount))
                    .foregroundStyle(by: .value("Category", "Too narrow"))
                BarMark(x: .value("Session", label), y: .value("Sweeps", session.inRangeCount))
                    .foregroundStyle(by: .value("Category", "In range"))
                BarMark(x: .value("Session", label), y: .value("Sweeps", session.tooWideCount))
                    .foregroundStyle(by: .value("Category", "Too wide"))
            }
        }
        .chartForegroundStyleScale(categoryScale)
        .chartLegend(position: .top, alignment: .leading)
        .chartXAxisLabel("Session", alignment: .center)
        .chartYAxis { AxisMarks(position: .leading) }
        .chartYAxisLabel("Sweeps", position: .leading)
    }
}

/// Each sweep's arc width, with the target range shaded.
private struct SessionChart: View {
    let session: SessionData

    private func category(_ distance: Float) -> String {
        if distance < session.lowerBound { return "Too narrow" }
        if distance > session.upperBound { return "Too wide" }
        return "In range"
    }

    var body: some View {
        Chart {
            RectangleMark(
                xStart: .value("Start", 0),
                xEnd: .value("End", max(session.sweepDistances.count, 1) + 1),
                yStart: .value("Lower", session.lowerBound),
                yEnd: .value("Upper", session.upperBound))
                .foregroundStyle(Color.green.opacity(0.12))
            RuleMark(y: .value("Target", session.targetDistance))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                .foregroundStyle(Color.gray)
            ForEach(Array(session.sweepDistances.enumerated()), id: \.offset) { index, distance in
                PointMark(x: .value("Sweep", index + 1), y: .value("Arc width", distance))
                    .foregroundStyle(by: .value("Category", category(distance)))
                    .symbolSize(18)
            }
        }
        .chartForegroundStyleScale(categoryScale)
        .chartLegend(position: .top, alignment: .leading)
        .chartXScale(domain: 0...(max(session.sweepDistances.count, 1) + 1))
        .chartXAxisLabel("Sweep number", alignment: .center)
        .chartYAxis { AxisMarks(position: .leading) }
        .chartYAxisLabel("Arc width (inches)", position: .leading)
    }
}
