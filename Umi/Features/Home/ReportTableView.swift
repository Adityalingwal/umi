import SwiftUI

struct ReportTableView: View {
    private static let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    let table: JobReportTable
    @State private var width = 0.0
    @State private var cutEdges: Edge.Set = []

    var body: some View {
        ScrollView(.horizontal) {
            ReportTableLayout(columnCount: table.alignments.count, availableWidth: width) {
                ForEach(Array(table.header.enumerated()), id: \.offset) { column, text in
                    ReportTableCell(
                        text: text,
                        alignment: table.alignments[column],
                        isHeader: true,
                        hasLineBelow: !table.rows.isEmpty
                    )
                }
                ForEach(Array(table.rows.enumerated()), id: \.offset) { row, cells in
                    ForEach(Array(cells.enumerated()), id: \.offset) { column, text in
                        ReportTableCell(
                            text: text,
                            alignment: table.alignments[column],
                            isHeader: false,
                            hasLineBelow: row < table.rows.count - 1
                        )
                    }
                }
            }
            .clipShape(Self.shape)
            .overlay(Self.shape.strokeBorder(.white.opacity(0.15)))
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .mask { ReportTableFade(cutEdges: cutEdges) }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .onScrollGeometryChange(for: Edge.Set.self) { geometry in
            var edges: Edge.Set = []
            if geometry.contentOffset.x > 1 { edges.insert(.leading) }
            if geometry.contentOffset.x + geometry.containerSize.width < geometry.contentSize.width - 1 {
                edges.insert(.trailing)
            }
            return edges
        } action: { _, edges in
            cutEdges = edges
        }
    }
}

private struct ReportTableCell: View {
    let text: AttributedString
    let alignment: JobReportTable.Alignment
    let isHeader: Bool
    let hasLineBelow: Bool

    var body: some View {
        ReportText(text: text.characters.isEmpty ? AttributedString(" ") : text, isStrong: isHeader)
            .multilineTextAlignment(textAlignment)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: frameAlignment)
            .background(.white.opacity(isHeader ? 0.08 : 0))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(.white.opacity(hasLineBelow ? 0.12 : 0))
                    .frame(height: 1)
            }
    }

    private var textAlignment: TextAlignment {
        switch alignment {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private var frameAlignment: Alignment {
        switch alignment {
        case .leading: .topLeading
        case .center: .top
        case .trailing: .topTrailing
        }
    }
}

// A table wider than its place fades out at the edge where more of it is hidden.
private struct ReportTableFade: View {
    private static let fadeWidth = 32.0

    let cutEdges: Edge.Set

    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [cutEdges.contains(.leading) ? .clear : .black, .black],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fadeWidth)
            Rectangle()
            LinearGradient(colors: [.black, cutEdges.contains(.trailing) ? .clear : .black],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fadeWidth)
        }
    }
}
