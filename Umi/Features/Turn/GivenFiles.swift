import OSLog

// The files the conversation is asked with: those of the last answered question that came with files, for this run
// only. A question's new files take over only once it goes to the brain, and give way again if it gets no answer.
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

    private struct Earlier {
        let question: ChatMessage.ID
        let files: [GivenFile]
    }

    private let reader = GivenFileReader()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private(set) var current: [GivenFile] = []
    private var earlier: Earlier?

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

    // New files replace the earlier ones, also when none of them can be read; the log names only their kinds.
    func use(_ reading: Reading?, for question: ChatMessage.ID) {
        guard let reading else { return }
        earlier = Earlier(question: question, files: current)
        current = reading.files
        logger.notice("The question came with new files: \(reading.kinds, privacy: .public)")
    }

    func end(_ question: ChatMessage.ID, isAnswered: Bool) {
        guard let earlier, earlier.question == question else { return }
        self.earlier = nil
        guard !isAnswered else { return }
        current = earlier.files
        logger.notice("The question got no answer, so the earlier files are asked with again")
    }

    func logSent() {
        let kinds = current.map(\.kind.rawValue).joined(separator: ", ")
        let count = current.count
        logger.notice(
            "The question goes to the brain with files: \(count, privacy: .public) (\(kinds, privacy: .public))"
        )
    }

    func forget() {
        earlier = nil
        guard !current.isEmpty else { return }
        current = []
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
