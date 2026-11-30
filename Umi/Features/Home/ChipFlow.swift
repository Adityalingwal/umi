import SwiftUI

// Lays chips out in rows from the left, starting a new row when the next chip does not fit.
struct ChipFlow: Layout {
    let spacing: CGFloat
    // A longer chip is cut, so one chip never takes a whole row.
    let widestChild: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let rows = rows(of: subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var top = bounds.minY
        for row in rows(of: subviews, width: bounds.width) {
            var left = bounds.minX
            for index in row.indices {
                let chipSize = size(of: subviews[index], width: bounds.width)
                subviews[index].place(at: CGPoint(x: left, y: top), proposal: ProposedViewSize(chipSize))
                left += chipSize.width + spacing
            }
            top += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func size(of subview: LayoutSubview, width: CGFloat) -> CGSize {
        subview.sizeThatFits(ProposedViewSize(width: min(width, widestChild), height: nil))
    }

    private func rows(of subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let chipSize = size(of: subviews[index], width: width)
            if !row.indices.isEmpty, row.width + spacing + chipSize.width > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + chipSize.width
            row.height = max(row.height, chipSize.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty {
            rows.append(row)
        }
        return rows
    }
}
