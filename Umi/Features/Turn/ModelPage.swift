import Foundation

// The text of the second call, as the one HTML document the board loads: a code fence or words around it are left out.
nonisolated struct ModelPage: Sendable {
    // A page is about 300 kB at its longest seen; this is far past that and far below what the board could not take.
    private static let mostCharacters = 1_500_000

    let html: String

    init?(_ answer: String) {
        var text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            text = String(text.drop { $0 != "\n" }.dropFirst())
            if let fence = text.range(of: "```", options: .backwards) {
                text = String(text[..<fence.lowerBound])
            }
        }
        guard let start = text.range(of: #"<!doctype|<html"#, options: [.regularExpression, .caseInsensitive]),
              text.count <= Self.mostCharacters else { return nil }
        var page = text[start.lowerBound...]
        if let end = page.range(of: "</html>", options: [.backwards, .caseInsensitive]) {
            page = page[..<end.upperBound]
        }
        html = String(page).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
