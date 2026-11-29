import Foundation
import OSLog

// The files questions are asked with, for this run only. A question that came with files is asked with those; any
// other question with the files of the newest question the user sees answered that came with files. Each question's
// files are kept apart, so a question that ends late, unanswered, can never hand its files to another question.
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
    }

    private struct Sent {
        let order: Int
        let given: [Given]
    }

    private let reader = GivenFileReader()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private var answered = Sent(order: 0, given: [])
    private var unanswered: [ChatMessage.ID: Sent] = [:]
    private var sentCount = 0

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
        return Reading(
            given: readings.compactMap { reading, place in
                guard case .read(let file) = reading else { return nil }
                return Given(file: file, place: place)
            },
            cannotRead: readings.compactMap { reading, _ in
                guard case let .cannotRead(name, _, problem) = reading else { return nil }
                return CannotRead(name: name, problem: problem)
            },
            kinds: Self.describe(readings.map(\.reading))
        )
    }

    // New files are this question's own, also when none of them can be read; the log names only their kinds.
    func use(_ reading: Reading?, for question: ChatMessage.ID) {
        guard let reading else { return }
        sentCount += 1
        unanswered[question] = Sent(order: sentCount, given: reading.given)
        logger.notice("The question came with new files: \(reading.kinds, privacy: .public)")
    }

    // A question still ending whose answer the user already sees counts as answered, in the order questions were sent.
    func files(for question: ChatMessage.ID, hasAnswer: (ChatMessage.ID) -> Bool) -> [Given] {
        if let own = unanswered[question] {
            return own.given
        }
        let shown = unanswered.filter { $0.key != question && hasAnswer($0.key) }.values.max { $0.order < $1.order }
        guard let shown, shown.order > answered.order else { return answered.given }
        return shown.given
    }

    // An answered question's files go with the follow-ups, unless a newer answered question came with files.
    func end(_ question: ChatMessage.ID, isAnswered: Bool) {
        guard let sent = unanswered.removeValue(forKey: question) else { return }
        guard isAnswered else {
            logger.notice("The question got no answer, so the follow-ups keep the files they had")
            return
        }
        if sent.order > answered.order {
            answered = sent
        }
    }

    func logSent(_ files: [GivenFile]) {
        let kinds = files.map(\.kind.rawValue).joined(separator: ", ")
        let count = files.count
        logger.notice(
            "The question goes to the brain with files: \(count, privacy: .public) (\(kinds, privacy: .public))"
        )
    }

    func forget() {
        unanswered = [:]
        guard !answered.given.isEmpty else { return }
        answered = Sent(order: sentCount, given: [])
        logger.notice("The files the conversation was asked with are forgotten")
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
