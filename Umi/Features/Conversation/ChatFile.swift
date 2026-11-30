import Foundation

nonisolated struct ChatFile: Sendable {
    enum Reading: Sendable {
        case noFile
        case messages([ChatMessage])
        case setAside
        case unreadable
    }

    private struct SavedMessage: Codable {
        let author: ChatMessage.Author
        let text: String
        let time: Date
        let way: ChatMessage.Way
        // Left out when a message has no file, so a chat without files is saved as before.
        let files: [SavedFile]?
        // Only on Umi's line about a job's end, so a chat without one is saved as before.
        let jobFiles: SavedJobFiles?
        // Only on an answer that used the web, so a chat without one is saved as before.
        let sources: [SavedSource]?
    }

    // A page an answer used: its address and the site's name.
    private struct SavedSource: Codable {
        let url: String
        let name: String
    }

    // The job and the names of the files it made in its own folder; a click finds them there again.
    private struct SavedJobFiles: Codable {
        let job: UUID
        let names: [String]
    }

    // A file's name and place only; a pasted picture has no place.
    private struct SavedFile: Codable {
        let name: String
        let place: String?
    }

    private let folder: URL
    private var file: URL { folder.appending(path: "chat.json") }
    private var setAsideFile: URL { folder.appending(path: "chat-unreadable.json") }

    init(folder: URL) {
        self.folder = folder
    }

    @concurrent
    func read() async -> Reading {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: file.path) else { return .noFile }
        do {
            let data = try Data(contentsOf: file)
            let saved = try Self.decoder.decode([SavedMessage].self, from: data)
            return .messages(saved.map(Self.message(from:)))
        } catch {
            return setAside(fileManager: fileManager)
        }
    }

    @concurrent
    func write(_ messages: [ChatMessage]) async throws {
        let saved = messages.map(Self.saved(from:))
        let data = try Self.encoder.encode(saved)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }

    @concurrent
    func clear() async throws {
        try await write([])
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: setAsideFile.path) else { return }
        try fileManager.removeItem(at: setAsideFile)
    }

    // One set-aside name, so a newer unreadable file replaces an older one and Clear chat has one file to delete.
    private func setAside(fileManager: FileManager) -> Reading {
        do {
            if fileManager.fileExists(atPath: setAsideFile.path) {
                try fileManager.removeItem(at: setAsideFile)
            }
            try fileManager.moveItem(at: file, to: setAsideFile)
            return .setAside
        } catch {
            return .unreadable
        }
    }

    private static func saved(from message: ChatMessage) -> SavedMessage {
        let files = message.files.map { SavedFile(name: $0.name, place: $0.place?.path) }
        let sources = message.sources.map { SavedSource(url: $0.address.absoluteString, name: $0.siteName) }
        return SavedMessage(
            author: message.author,
            text: message.text,
            time: message.time,
            way: message.way,
            files: files.isEmpty ? nil : files,
            jobFiles: message.madeFiles.map { SavedJobFiles(job: $0.jobID, names: $0.names) },
            sources: sources.isEmpty ? nil : sources
        )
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

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
