import Foundation

// A file the user gave, as read for the brain. It lives in memory only and is never saved or logged.
nonisolated struct GivenFile: Sendable {
    enum Content: Sendable {
        // A PDF's text comes page by page; other documents have no pages.
        case pages([String])
        case text(String)
        case pictureJPEG(Data)
    }

    let name: String
    let kind: GivenFileKind
    let content: Content

    var documentText: String? {
        text(from: "The user gave the file")
    }

    // The same text, said to be the document the front window shows.
    var frontWindowText: String? {
        text(from: "The front window shows the file")
    }

    var pictureJPEG: Data? {
        guard case .pictureJPEG(let data) = content else { return nil }
        return data
    }

    private func text(from origin: String) -> String? {
        switch content {
        case .pages(let pages):
            let body = pages.enumerated().map { "[Page \($0.offset + 1)]\n\($0.element)" }.joined(separator: "\n\n")
            let count = pages.count == 1 ? "1 page" : "\(pages.count) pages"
            return introduction(origin, "\(kind.documentName) of \(count)", pageByPage: true) + "\n" + enclosed(body)
        case .text(let text):
            return introduction(origin, kind.documentName, pageByPage: false) + "\n" + enclosed(text)
        case .pictureJPEG:
            return nil
        }
    }

    private func introduction(_ origin: String, _ what: String, pageByPage: Bool) -> String {
        let order = pageByPage ? ", page by page," : ""
        return "\(origin) \"\(name)\", \(what). "
            + "Its whole text follows\(order) between the lines \"Start of \(name)\" and \"End of \(name)\"."
    }

    private func enclosed(_ body: String) -> String {
        "Start of \(name)\n\(body)\nEnd of \(name)"
    }
}
