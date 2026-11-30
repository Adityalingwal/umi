import Foundation

// The lines of the report's Markdown that hold one table, found from the lines the reader gives its cells: the header
// line, the delimiter row, then one line per row until a blank line or the next block.
nonisolated struct JobReportTableSource {
    private let lines: ArraySlice<String>

    var text: String {
        lines.joined(separator: "\n")
    }

    init?(table: AttributedString, document: [String], nextBlockLine: Int?) {
        guard let headerLine = Self.headerLine(of: table), document.indices.contains(headerLine - 1) else { return nil }
        let first = headerLine - 1
        let limit = min(document.count, (nextBlockLine ?? Int.max) - 1)
        var end = first + 1
        while end < limit, !document[end].allSatisfy(\.isWhitespace) {
            end += 1
        }
        lines = document[first..<end]
    }

    func hasCells(beyond columnCount: Int) -> Bool {
        lines.dropFirst(2).contains { Self.cellCount(in: $0) > columnCount }
    }

    private static func headerLine(of table: AttributedString) -> Int? {
        for run in table.runs {
            guard let line = run.markdownSourcePosition?.startLine else { continue }
            for component in run.presentationIntent?.components ?? [] {
                switch component.kind {
                case .tableHeaderRow: return line
                case .tableRow(let index): return line - 1 - index
                default: continue
                }
            }
        }
        return nil
    }

    // Cells are split at every pipe no backslash escapes, also inside code, as GitHub's tables split them; an outer
    // pipe at either end of the row opens or closes it and splits nothing.
    private static func cellCount(in line: String) -> Int {
        let row = line.trimmingCharacters(in: .whitespaces)
        var pipes: [String.Index] = []
        var isEscaped = false
        for index in row.indices {
            if isEscaped {
                isEscaped = false
            } else if row[index] == "\\" {
                isEscaped = true
            } else if row[index] == "|" {
                pipes.append(index)
            }
        }
        let leading = pipes.first == row.startIndex ? 1 : 0
        let trailing = pipes.count > leading && pipes.last.map { row.index(after: $0) == row.endIndex } == true ? 1 : 0
        return pipes.count - leading - trailing + 1
    }
}
