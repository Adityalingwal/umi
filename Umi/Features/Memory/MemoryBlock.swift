// The memory as one text, built fresh for each question and each job from the notes at that moment: never stored, so
// a note that was removed is gone from the next one. Each note carries its id and kind, and the text says how full the
// memory is. A question also carries the offers the user declined, so none is offered again; a job never does. Notes
// and declined offers hold no angle bracket, so none can end the block or pass for a tag.
nonisolated enum MemoryBlock {
    static let off = "Memory is off."

    static func text(of notes: [MemoryNote], declined: [DeclinedOffer] = []) -> String {
        let used = notes.reduce(0) { $0 + $1.text.count }
        let lines = notes.isEmpty
            ? ["No notes yet."]
            : notes.map { "[\($0.id), \($0.kind.rawValue)] " + MemoryNote.clean($0.text) }
        let declinedLines = declined.isEmpty ? [] : [
            "The user did not keep these offers. Do not offer them again; this limits offers only.",
            "<declined>"
        ] + declined.map { "- " + MemoryNote.clean($0.text) } + ["</declined>"]
        return ([
            """
            What Umi remembers about the user, kept on this Mac: \(used) of \(MemoryLimit.characters) characters used. \
            Each note is a line with its id and kind, then its words.
            """,
            "<memory>"
        ] + lines + ["</memory>"] + declinedLines).joined(separator: "\n")
    }
}
