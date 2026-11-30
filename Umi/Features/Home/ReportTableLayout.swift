import SwiftUI

// Lays a table's cells out row by row. Each column gets the width its widest cell wants; when the table is wider than
// the width it has, the widest columns give up width first, down to a narrowest width, and their cells wrap. A table
// too wide even then is scrolled sideways by its view, so its columns keep their own width up to a widest one.
struct ReportTableLayout: Layout {
    private static let narrowestColumn = 96.0
    private static let widestScrolledColumn = 280.0

    let columnCount: Int
    let availableWidth: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = columnWidths(of: subviews)
        let heights = rowHeights(of: subviews, widths: widths)
        return CGSize(width: widths.reduce(0, +), height: heights.reduce(0, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = columnWidths(of: subviews)
        let heights = rowHeights(of: subviews, widths: widths)
        var top = bounds.minY
        for (row, height) in heights.enumerated() {
            var leading = bounds.minX
            for (column, width) in widths.enumerated() {
                let index = row * columnCount + column
                guard subviews.indices.contains(index) else { return }
                subviews[index].place(
                    at: CGPoint(x: leading, y: top),
                    proposal: ProposedViewSize(width: width, height: height)
                )
                leading += width
            }
            top += height
        }
    }

    private func columnWidths(of subviews: Subviews) -> [Double] {
        guard columnCount > 0 else { return [] }
        var wanted = Array(repeating: 0.0, count: columnCount)
        for (index, subview) in subviews.enumerated() {
            wanted[index % columnCount] = max(wanted[index % columnCount], subview.sizeThatFits(.unspecified).width)
        }
        // Each width is rounded up so a cell never wraps by a fraction of a point; the space leaves room for that.
        let space = availableWidth > 0 ? availableWidth - Double(columnCount) : wanted.reduce(0, +)
        return Self.share(space, wanted: wanted).map { $0.rounded(.up) }
    }

    private func rowHeights(of subviews: Subviews, widths: [Double]) -> [Double] {
        guard columnCount > 0 else { return [] }
        let rowCount = (subviews.count + columnCount - 1) / columnCount
        return (0..<rowCount).map { row in
            widths.indices.reduce(0.0) { tallest, column in
                let index = row * columnCount + column
                guard subviews.indices.contains(index) else { return tallest }
                let size = subviews[index].sizeThatFits(ProposedViewSize(width: widths[column], height: nil))
                return max(tallest, size.height)
            }
        }
    }

    // Finds the one cap on column width that makes the columns fill the space, by halving the range.
    private static func share(_ space: Double, wanted: [Double]) -> [Double] {
        guard wanted.reduce(0, +) > space else { return wanted }
        let floors = wanted.map { min($0, narrowestColumn) }
        guard floors.reduce(0, +) < space else { return wanted.map { min($0, widestScrolledColumn) } }
        let width = { (cap: Double) in zip(wanted, floors).map { max($1, min($0, cap)) } }
        var low = 0.0
        var high = wanted.max() ?? 0
        for _ in 0..<40 {
            let cap = (low + high) / 2
            if width(cap).reduce(0, +) > space {
                high = cap
            } else {
                low = cap
            }
        }
        return width(low)
    }
}
