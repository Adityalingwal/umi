import Foundation

// Decided by the name's extension only, so a folder, a package or any other kind is never opened to find out.
nonisolated enum GivenFileKind: String, Sendable {
    case pdf
    case plainText = "text"
    case markdown
    case csv
    case rtf
    case word
    case png
    case jpeg
    case heic
    case pastedPicture = "pasted picture"
    case other

    init(fileAt place: URL) {
        switch place.pathExtension.lowercased() {
        case "pdf": self = .pdf
        case "txt", "text": self = .plainText
        case "md", "markdown": self = .markdown
        case "csv": self = .csv
        case "rtf": self = .rtf
        case "docx": self = .word
        case "png": self = .png
        case "jpg", "jpeg": self = .jpeg
        case "heic": self = .heic
        default: self = .other
        }
    }

    var isPicture: Bool {
        switch self {
        case .png, .jpeg, .heic, .pastedPicture: true
        default: false
        }
    }

    // How the brain is told what kind of document came.
    var documentName: String {
        switch self {
        case .pdf: "a PDF"
        case .markdown: "a Markdown file"
        case .csv: "a CSV file"
        case .rtf: "an RTF document"
        case .word: "a Word document"
        default: "a text file"
        }
    }
}
