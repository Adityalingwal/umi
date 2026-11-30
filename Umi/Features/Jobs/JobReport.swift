import Foundation

// The report's Markdown as blocks the panel can draw; what it cannot draw (code) stays plain text.
nonisolated struct JobReport: Sendable {
    enum Block: Sendable {
        case heading(level: Int, text: AttributedString)
        case paragraph(AttributedString)
        case listItem(marker: String, depth: Int, text: AttributedString)
        case quote(AttributedString)
        case table(JobReportTable)
        case plain(String)
        case rule
    }

    private static let webSchemes: Set = ["http", "https"]

    let blocks: [Block]

    @concurrent
    static func read(from url: URL) async throws -> JobReport {
        let markdown = try String(contentsOf: url, encoding: .utf8)
        var options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        options.appliesSourcePositionAttributes = true
        let report = try AttributedString(markdown: markdown, options: options)
        let lines = markdown.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        return JobReport(blocks: blocks(in: report, lines: lines))
    }

    private static func blocks(in report: AttributedString, lines: [String]) -> [Block] {
        var groups: [(intent: PresentationIntent?, text: AttributedString)] = []
        for run in report.runs {
            let piece = webLinksOnly(AttributedString(report[run.range]))
            if let last = groups.last, sameBlock(last.intent, run.presentationIntent) {
                groups[groups.count - 1].text += piece
            } else {
                groups.append((run.presentationIntent, piece))
            }
        }
        var lastListItem: Int?
        return groups.indices.map { index in
            let group = groups[index]
            guard let columns = tableColumns(in: group.intent) else {
                return block(for: group.intent, text: group.text, lastListItem: &lastListItem)
            }
            let next = groups.indices.contains(index + 1) ? firstLine(of: groups[index + 1].text) : nil
            return table(group.text, columns: columns, lines: lines, nextBlockLine: next)
        }
    }

    // The reader drops the cells of a row beyond its header's, so such a table is shown as its own Markdown instead,
    // with nothing left out.
    private static func table(
        _ text: AttributedString,
        columns: [PresentationIntent.TableColumn],
        lines: [String],
        nextBlockLine: Int?
    ) -> Block {
        if let source = JobReportTableSource(table: text, document: lines, nextBlockLine: nextBlockLine),
           source.hasCells(beyond: columns.count) {
            return .plain(source.text)
        }
        return .table(JobReportTable(text, columns: columns))
    }

    private static func firstLine(of text: AttributedString) -> Int? {
        text.runs.lazy.compactMap { $0.markdownSourcePosition?.startLine }.first
    }

    // The cells of a table are one block, so the table is drawn as a whole.
    private static func sameBlock(_ first: PresentationIntent?, _ second: PresentationIntent?) -> Bool {
        if let firstTable = table(in: first), let secondTable = table(in: second) {
            return firstTable == secondTable
        }
        return first == second
    }

    private static func table(in intent: PresentationIntent?) -> Int? {
        intent?.components.first { component in
            if case .table = component.kind { return true }
            return false
        }?.identity
    }

    private static func tableColumns(in intent: PresentationIntent?) -> [PresentationIntent.TableColumn]? {
        for component in intent?.components ?? [] {
            if case .table(let columns) = component.kind { return columns }
        }
        return nil
    }

    private static func block(
        for intent: PresentationIntent?,
        text: AttributedString,
        lastListItem: inout Int?
    ) -> Block {
        let kinds = intent?.components.map(\.kind) ?? []
        for kind in kinds {
            switch kind {
            case .codeBlock: return .plain(String(text.characters).trimmingCharacters(in: .newlines))
            case .thematicBreak: return .rule
            case .header(let level): return .heading(level: level, text: text)
            case .blockQuote: return .quote(text)
            case .listItem(let ordinal):
                return listItem(ordinal: ordinal, in: intent, kinds: kinds, text: text, lastListItem: &lastListItem)
            default: continue
            }
        }
        return .paragraph(text)
    }

    // A second paragraph in the same item gets no marker of its own.
    private static func listItem(
        ordinal: Int,
        in intent: PresentationIntent?,
        kinds: [PresentationIntent.Kind],
        text: AttributedString,
        lastListItem: inout Int?
    ) -> Block {
        let item = intent?.components.first { if case .listItem = $0.kind { true } else { false } }?.identity
        let isOrdered = kinds.first { $0 == .orderedList || $0 == .unorderedList } == .orderedList
        let depth = kinds.count { $0 == .orderedList || $0 == .unorderedList }
        let marker = item == lastListItem ? "" : (isOrdered ? "\(ordinal)." : "•")
        lastListItem = item
        return .listItem(marker: marker, depth: depth, text: text)
    }

    // A link from the web may point at a file or another app, so only a web link stays a link.
    private static func webLinksOnly(_ piece: AttributedString) -> AttributedString {
        var piece = piece
        for run in piece.runs {
            if let link = run.link, !webSchemes.contains(link.scheme?.lowercased() ?? "") {
                piece[run.range].link = nil
            }
            if run.imageURL != nil {
                piece[run.range].imageURL = nil
            }
        }
        return piece
    }
}
