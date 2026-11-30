import Foundation

// The file or web page the front window showed when Right Option went down: its place or address only.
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
            guard address.host()?.isEmpty == false else { return nil }
            self = .page(address)
        default:
            return nil
        }
    }

    private static let textKinds: Set<GivenFileKind> = [.pdf, .plainText, .markdown, .csv, .rtf, .word]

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
