import Foundation

// The small icon a file's chip shows, from its name only.
enum FileSymbol {
    private static let pictureExtensions: Set<String> = ["png", "jpg", "jpeg", "heic"]

    static func name(for file: SentFile) -> String {
        guard file.place != nil else { return "photo" }
        let fileExtension = (file.name as NSString).pathExtension.lowercased()
        return pictureExtensions.contains(fileExtension) ? "photo" : "doc.text"
    }
}
