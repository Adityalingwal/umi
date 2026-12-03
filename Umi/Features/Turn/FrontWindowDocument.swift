import Foundation

// The file or web page the front window showed when the talk key went down: its place or address only.
nonisolated enum FrontWindowDocument: Sendable {
    case file(URL)
    case page(URL)

    // Only a document Umi reads as text is offered; a picture is already in the screen picture.
    init?(address: URL) {
        switch address.scheme?.lowercased() {
        case "file":
            guard !address.hasDirectoryPath, Self.textKinds.contains(GivenFileKind(fileAt: address)) else { return nil }
            self = .file(address)
        case "http", "https":
            guard Self.isPublic(address) else { return nil }
            self = .page(address)
        default:
            return nil
        }
    }

    private static let textKinds: Set<GivenFileKind> = [.pdf, .plainText, .markdown, .csv, .rtf, .word]

    // Only an address whose host is a public name is offered: never one with a user name or password, of this Mac
    // or a local network, or with an IP address in any spelling, since such an address could hand the brain a secret
    // or a local service. A host's last label must be letters only, which no IP address has.
    private static func isPublic(_ address: URL) -> Bool {
        guard address.user == nil, address.password == nil,
              var host = address.host(percentEncoded: false)?.lowercased() else { return false }
        if host.hasSuffix(".") {
            host.removeLast()
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 1, let last = labels.last, !last.isEmpty,
              last.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        return host != "localhost" && !host.hasSuffix(".localhost") && !host.hasSuffix(".local")
    }

    var offer: FrontDocument {
        switch self {
        case .file(let place): .offeredFile(name: place.lastPathComponent, kind: GivenFileKind(fileAt: place))
        case .page: .offeredPage
        }
    }

    // What the log may say: the kind, never a name or an address.
    var kind: String {
        switch self {
        case .file(let place): GivenFileKind(fileAt: place).rawValue
        case .page: "web page"
        }
    }
}
