// Tells, as a drawing answer streams in, which text is the SVG itself: what follows the first line up to the SVG's
// closing tag, which the drawing reader announces. A spoken answer, and a show-again, have none.
nonisolated struct DrawingRegions {
    private enum Region {
        case head
        case body
        case foot
    }

    private var region = Region.head

    var isInHead: Bool {
        region == .head
    }

    var isInBody: Bool {
        region == .body
    }

    mutating func bodyBegins() {
        region = .body
    }

    mutating func bodyEnded() {
        region = .foot
    }
}
