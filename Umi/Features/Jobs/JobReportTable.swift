import Foundation

// A Markdown table of the report: its header, its rows, and how each column is aligned.
nonisolated struct JobReportTable: Sendable {
    enum Alignment: Sendable {
        case leading
        case center
        case trailing
    }

    private static let headerRow = -1

    let alignments: [Alignment]
    let header: [AttributedString]
    let rows: [[AttributedString]]

    // Cells are placed by their row and column, since an empty cell has no text: a row with fewer cells than the header
    // gets empty ones. A row of only empty cells has no text at all, so it shows between other rows but not at the end.
    init(_ table: AttributedString, columns: [PresentationIntent.TableColumn]) {
        var cells: [Int: [Int: AttributedString]] = [:]
        for run in table.runs {
            guard let place = Self.place(in: run.presentationIntent) else { continue }
            cells[place.row, default: [:]][place.column, default: AttributedString()] += table[run.range]
        }
        let row = { (index: Int) in columns.indices.map { cells[index]?[$0] ?? AttributedString() } }
        let bodyRows = cells.keys.filter { $0 != Self.headerRow }
        alignments = columns.map { Self.alignment(of: $0) }
        header = row(Self.headerRow)
        rows = bodyRows.max().map { (min(1, bodyRows.min() ?? 1)...$0).map(row) } ?? []
    }

    private static func place(in intent: PresentationIntent?) -> (row: Int, column: Int)? {
        var row: Int?
        var column: Int?
        for component in intent?.components ?? [] {
            switch component.kind {
            case .tableHeaderRow: row = headerRow
            case .tableRow(let index): row = index
            case .tableCell(let index): column = index
            default: continue
            }
        }
        guard let row, let column else { return nil }
        return (row, column)
    }

    private static func alignment(of column: PresentationIntent.TableColumn) -> Alignment {
        switch column.alignment {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }
}
