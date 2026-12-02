struct Drawing {
    static let viewBox = "0 0 900 600"

    let title: String
    let definitions: [String]
    let steps: [DrawingStep]

    // The whole drawing as one SVG document, as the brain wrote it, to hand back for an edit or a question.
    var document: String {
        let parts = definitions + steps.map(\.markup)
        return (["<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"\(Self.viewBox)\">"] + parts + ["</svg>"])
            .joined(separator: "\n")
    }
}
