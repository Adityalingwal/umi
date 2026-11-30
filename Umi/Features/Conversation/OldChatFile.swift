import Foundation

// The chat as builds before the database saved it, in `chat.json`; it is only read, once, to become the chat.
nonisolated struct OldChatFile: Sendable {
    enum Reading: Sendable {
        case noFile
        // An empty file or an empty list gives no messages.
        case messages([ChatMessage])
        case unreadable
    }

    private struct SavedMessage: Decodable {
        let author: ChatMessage.Author
        let text: String
        let time: Date
        let way: ChatMessage.Way
        let files: [SavedFile]?
        let jobFiles: SavedJobFiles?
        let sources: [SavedSource]?
    }

    private struct SavedSource: Decodable {
        let url: String
        let name: String
    }

    private struct SavedJobFiles: Decodable {
        let job: UUID
        let names: [String]
    }

    private struct SavedFile: Decodable {
        let name: String
        let place: String?
    }

    static let name = "chat.json"
    static let setAsideName = "chat-unreadable.json"

    let file: URL

    init(folder: URL) {
        file = folder.appending(path: Self.name)
    }

    // Each message and each thing attached to it gets its id here, once.
    func read() -> Reading {
        guard FileManager.default.fileExists(atPath: file.path) else { return .noFile }
        do {
            let data = try Data(contentsOf: file)
            guard let text = String(bytes: data, encoding: .utf8) else { return .unreadable }
            guard !text.allSatisfy(\.isWhitespace) else { return .messages([]) }
            let saved = try Self.decoder.decode([SavedMessage].self, from: data)
            return .messages(saved.map(Self.message(from:)))
        } catch {
            return .unreadable
        }
    }

    private static func message(from saved: SavedMessage) -> ChatMessage {
        ChatMessage(
            id: UUID(),
            author: saved.author,
            text: saved.text,
            time: saved.time,
            way: saved.way,
            isFailureLine: false,
            files: (saved.files ?? []).map { file in
                SentFile(id: UUID(), name: file.name, place: file.place.map { URL(filePath: $0) })
            },
            madeFiles: saved.jobFiles.map { MadeFiles(jobID: $0.job, names: $0.names) },
            sources: (saved.sources ?? []).compactMap { AnswerSource(address: $0.url, siteName: $0.name) }
        )
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
