import OSLog

// The files questions are asked with, for this run only. A question that came with files is asked with those; any
// other question with the files of the newest question the user sees answered that came with files. Each question's
// files are kept apart, so a question that ends late, unanswered, can never hand its files to another question.
final class GivenFiles {
    struct CannotRead {
        let name: String
        let problem: GivenFileReading.Problem
    }

    struct Reading {
        let files: [GivenFile]
        let cannotRead: [CannotRead]
        fileprivate let kinds: String
    }

    private struct Sent {
        let order: Int
        let files: [GivenFile]
    }

    private let reader = GivenFileReader()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private var answered = Sent(order: 0, files: [])
    private var unanswered: [ChatMessage.ID: Sent] = [:]
    private var sentCount = 0

    // Reads only; nothing changes until the question is sent.
    func read(_ waiting: [WaitingFile]) async -> Reading? {
        guard !waiting.isEmpty else { return nil }
        var readings: [GivenFileReading] = []
        for file in waiting {
            switch file.source {
            case .file(let place): readings.append(await reader.read(fileAt: place))
            case .pastedPicture(let data): readings.append(await reader.read(pastedPicture: data, named: file.name))
            }
        }
        return Reading(
            files: readings.compactMap { reading in
                guard case .read(let file) = reading else { return nil }
                return file
            },
            cannotRead: readings.compactMap { reading in
                guard case let .cannotRead(name, _, problem) = reading else { return nil }
                return CannotRead(name: name, problem: problem)
            },
            kinds: Self.describe(readings)
        )
    }

    // New files are this question's own, also when none of them can be read; the log names only their kinds.
    func use(_ reading: Reading?, for question: ChatMessage.ID) {
        guard let reading else { return }
        sentCount += 1
        unanswered[question] = Sent(order: sentCount, files: reading.files)
        logger.notice("The question came with new files: \(reading.kinds, privacy: .public)")
    }

    // A question still ending whose answer the user already sees counts as answered, in the order questions were sent.
    func files(for question: ChatMessage.ID, hasAnswer: (ChatMessage.ID) -> Bool) -> [GivenFile] {
        if let own = unanswered[question] {
            return own.files
        }
        let shown = unanswered.filter { $0.key != question && hasAnswer($0.key) }.values.max { $0.order < $1.order }
        guard let shown, shown.order > answered.order else { return answered.files }
        return shown.files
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
        guard !answered.files.isEmpty else { return }
        answered = Sent(order: sentCount, files: [])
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
