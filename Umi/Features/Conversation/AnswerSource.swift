import Foundation

// A web page an answer used, shown as a chip under the answer: its address and the site's name.
nonisolated struct AnswerSource: Equatable, Sendable {
    private static let webSchemes: Set = ["http", "https"]

    let address: URL
    let siteName: String

    // Only a web page becomes a source: the address comes from a brain that read pages from the web, and a click
    // hands it to the system to open.
    init?(address text: String, siteName: String) {
        guard let address = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = address.scheme?.lowercased(), Self.webSchemes.contains(scheme),
              let host = address.host(), !host.isEmpty else { return nil }
        self.address = address
        let name = siteName.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        self.siteName = name.isEmpty ? host : name
    }
}
