import Foundation

// What the brain is told of the document the front window showed when a spoken question began. It is first only
// offered by its name or kind; its content goes only to a brain that answered that the question is about it.
nonisolated enum FrontDocument: Sendable {
    case offeredFile(name: String, kind: GivenFileKind)
    case offeredPage
    case read(GivenFile)
    case page(URL)

    var documentText: String? {
        guard case .read(let file) = self else { return nil }
        return file.frontWindowText
    }

    var carriesContent: Bool {
        switch self {
        case .read, .page: true
        case .offeredFile, .offeredPage: false
        }
    }

    var line: String? {
        switch self {
        case let .offeredFile(name, kind):
            "The front window shows the document \"\(name)\", \(kind.documentName). Its text was not sent."
        case .offeredPage:
            "The front window shows a web page. Its address was not sent."
        case .read:
            nil
        case .page(let address):
            "The front window shows the web page \(address.absoluteString). Read that page and answer from it."
        }
    }
}
