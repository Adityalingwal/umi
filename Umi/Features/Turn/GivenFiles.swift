import Foundation
import OSLog

// The files questions are asked with. A question that came with files is asked with those, as read when it was sent;
// any other question with the files of the newest question of its own chat the user sees answered that came with
// files, read again from where they are, also after a quit. A question's own files are kept apart until it ends, so a
// question that ends late or unanswered can never hand them to another question or another chat.
final class GivenFiles {
    struct CannotRead {
        let name: String
        let problem: GivenFileReading.Problem
    }

    // A file as read for the brain, with the place it was read from, so a job can be given a copy of it.
    struct Given {
        let file: GivenFile
        let place: URL?

        var forJob: JobUserFile {
            JobUserFile(name: file.name, source: jobSource)
        }

        // A job's Read tool takes PDFs, text, RTF, PNG and JPEG files but refuses Word and HEIC files as binary, so for
        // those the job gets what Umi read: the text, or the JPEG.
        private var jobSource: JobUserFile.Source {
            switch (file.kind, file.content, place) {
            case (.pastedPicture, _, _): .pastedPicture
            case (.word, .text(let text), _): .text(text)
            case (.heic, .pictureJPEG(let jpeg), _): .pictureJPEG(jpeg)
            case (.pdf, _, let place?), (.plainText, _, let place?), (.markdown, _, let place?), (.csv, _, let place?),
                 (.rtf, _, let place?), (.png, _, let place?), (.jpeg, _, let place?): .file(place)
            default: .unusableKind
            }
        }
    }

    struct Reading {
        let given: [Given]
        let cannotRead: [CannotRead]
        fileprivate let kinds: String
        // Each file's place and whether it was read, so its line is said once in its chat until it reads again.
        fileprivate let outcomes: [(place: URL, isRead: Bool)]
    }

    private let reader = GivenFileReader()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private var unanswered: [ChatMessage.ID: [Given]] = [:]
    // A file whose line Umi already said in a chat in this run; said again there only once it was read in between.
    private struct Said: Hashable {
        let chatID: UUID
        let place: URL
    }

    private var said: Set<Said> = []

    // Reads only; nothing changes until the question is sent.
    func read(_ waiting: [WaitingFile]) async -> Reading? {
        guard !waiting.isEmpty else { return nil }
        var readings: [(reading: GivenFileReading, place: URL?)] = []
        for file in waiting {
            switch file.source {
            case .file(let place): readings.append((await reader.read(fileAt: place), place))
            case .pastedPicture(let data):
                readings.append((await reader.read(pastedPicture: data, named: file.name), nil))
            }
        }
        return Self.reading(of: readings)
    }

    // The files of a later question, read again; a file that was moved or deleted is not found. Only a file whose line
    // was not said yet in this chat in this run is in `cannotRead`, whatever the reason it cannot be read now.
    func readAgain(_ sources: [SentFile.Source], inChat chatID: UUID) async -> Reading? {
        guard !sources.isEmpty else { return nil }
        var readings: [(reading: GivenFileReading, place: URL?)] = []
        var origins: [URL] = []
        for source in sources {
            switch source {
            case .file(let place):
                readings.append((await reader.read(fileAt: place), place))
                origins.append(place)
            case .keptPicture(let place):
                readings.append((await reader.read(keptPicture: place, named: SentFile.pastedPictureName), nil))
                origins.append(place)
            }
        }
        let reading = Self.reading(of: readings)
        logger.notice("The chat's files were read again from where they are: \(reading.kinds, privacy: .public)")
        let unsaid = zip(readings, origins).compactMap { read, origin -> CannotRead? in
            guard case let .cannotRead(name, _, problem) = read.reading else {
                said.remove(Said(chatID: chatID, place: origin))
                return nil
            }
            let isNew = said.insert(Said(chatID: chatID, place: origin)).inserted
            return isNew ? CannotRead(name: name, problem: problem) : nil
        }
        logger.notice("Files read again that Umi says it cannot read: \(unsaid.count, privacy: .public)")
        return Reading(given: reading.given, cannotRead: unsaid, kinds: reading.kinds, outcomes: [])
    }

    // New files are this question's own, also when none of them can be read; the log names only their kinds.
    func use(_ reading: Reading?, for question: QuestionPlace) {
        guard let reading else { return }
        unanswered[question.messageID] = reading.given
        for outcome in reading.outcomes {
            let key = Said(chatID: question.chatID, place: outcome.place)
            if outcome.isRead { said.remove(key) } else { said.insert(key) }
        }
        logger.notice("The question came with new files: \(reading.kinds, privacy: .public)")
    }

    // Nil when the question came with no files of its own.
    func ownFiles(of question: QuestionPlace) -> [Given]? {
        unanswered[question.messageID]
    }

    func end(_ question: QuestionPlace, isAnswered: Bool) {
        guard unanswered.removeValue(forKey: question.messageID) != nil, !isAnswered else { return }
        logger.notice("The question got no answer, so the follow-ups keep the files they had")
    }

    func logSent(_ files: [GivenFile]) {
        let kinds = files.map(\.kind.rawValue).joined(separator: ", ")
        let count = files.count
        logger.notice(
            "The question goes to the brain with files: \(count, privacy: .public) (\(kinds, privacy: .public))"
        )
    }

    // Clear chat: no question still being answered keeps its files.
    func forget() {
        unanswered = [:]
        said = []
    }

    // A deleted chat's files are never named in it again.
    func forget(chat chatID: UUID) {
        said = said.filter { $0.chatID != chatID }
    }

    private static func reading(of readings: [(reading: GivenFileReading, place: URL?)]) -> Reading {
        Reading(
            given: readings.compactMap { reading, place in
                guard case .read(let file) = reading else { return nil }
                return Given(file: file, place: place)
            },
            cannotRead: readings.compactMap { reading, _ in
                guard case let .cannotRead(name, _, problem) = reading else { return nil }
                return CannotRead(name: name, problem: problem)
            },
            kinds: describe(readings.map(\.reading)),
            outcomes: readings.compactMap { reading, place in
                guard let place else { return nil }
                if case .read = reading { return (place, true) }
                return (place, false)
            }
        )
    }

    private static func describe(_ readings: [GivenFileReading]) -> String {
        readings.map { reading in
            switch reading {
            case .read(let file): "\(file.kind.rawValue) read"
            case let .cannotRead(_, kind, problem): "\(kind.rawValue) not read (\(problem.rawValue))"
            }
        }.joined(separator: ", ")
    }
}
