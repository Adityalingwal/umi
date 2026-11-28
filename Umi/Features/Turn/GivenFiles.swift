import OSLog

// The files the conversation is asked with: those of the last question that came with files, for this run only.
final class GivenFiles {
    struct CannotRead {
        let name: String
        let problem: GivenFileReading.Problem
    }

    private let reader = GivenFileReader()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private(set) var current: [GivenFile] = []

    // New files replace the earlier ones, also when none of them can be read; the log names only their kinds.
    func take(_ waiting: [WaitingFile]) async -> [CannotRead] {
        guard !waiting.isEmpty else { return [] }
        var readings: [GivenFileReading] = []
        for file in waiting {
            switch file.source {
            case .file(let place): readings.append(await reader.read(fileAt: place))
            case .pastedPicture(let data): readings.append(await reader.read(pastedPicture: data, named: file.name))
            }
        }
        guard !Task.isCancelled else { return [] }
        current = readings.compactMap { reading in
            guard case .read(let file) = reading else { return nil }
            return file
        }
        logger.notice("The question came with new files: \(Self.describe(readings), privacy: .public)")
        return readings.compactMap { reading in
            guard case let .cannotRead(name, _, problem) = reading else { return nil }
            return CannotRead(name: name, problem: problem)
        }
    }

    func logSent() {
        let kinds = current.map(\.kind.rawValue).joined(separator: ", ")
        let count = current.count
        logger.notice(
            "The question goes to the brain with files: \(count, privacy: .public) (\(kinds, privacy: .public))"
        )
    }

    func forget() {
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
