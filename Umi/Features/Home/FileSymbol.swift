// The small icon a file's chip shows, from its name only, by the kinds Umi reads as pictures.
enum FileSymbol {
    static func name(for file: SentFile) -> String {
        guard let place = file.place else { return "photo" }
        switch GivenFileKind(fileAt: place) {
        case .png, .jpeg, .heic: return "photo"
        default: return "doc.text"
        }
    }
}
