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
            guard Self.isPublic(address) else { return nil }
            self = .page(address)
        default:
            return nil
        }
    }

    private static let textKinds: Set<GivenFileKind> = [.pdf, .plainText, .markdown, .csv, .rtf, .word]

    // An address with a user name or password in it, or of this Mac or a private network, is never offered: the brain
    // reads only public pages, and such an address could hand it a secret or a local service.
    private static func isPublic(_ address: URL) -> Bool {
        guard address.user == nil, address.password == nil,
              let host = address.host()?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[].")),
              !host.isEmpty else { return false }
        if host.contains(":") {
            return isPublicIPv6(host)
        }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { UInt8($0) }
        if numbers.count == 4, parts.count == 4 {
            return isPublicIPv4(numbers)
        }
        return parts.count > 1 && host != "localhost" && !host.hasSuffix(".localhost") && !host.hasSuffix(".local")
    }

    private static func isPublicIPv4(_ number: [UInt8]) -> Bool {
        switch (number[0], number[1]) {
        case (0, _), (10, _), (127, _), (169, 254), (192, 168): false
        case (172, 16...31), (100, 64...127): false
        default: true
        }
    }

    // Loopback, unspecified, link-local (fe80::/10), unique local (fc00::/7) and IPv4-mapped addresses are not public.
    private static func isPublicIPv6(_ host: String) -> Bool {
        let address = host.split(separator: "%").first.map(String.init) ?? host
        let local = ["fe8", "fe9", "fea", "feb", "fc", "fd", "::ffff:"]
        return address != "::1" && address != "::" && !local.contains { address.hasPrefix($0) }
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
