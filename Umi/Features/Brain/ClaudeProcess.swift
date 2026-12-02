import Foundation
import OSLog

final class ClaudeProcess {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")

    var isRunning: Bool { process.isRunning }

    init(executableURL: URL, arguments: [String], environment: [String: String]) {
        process.executableURL = executableURL
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
    }

    // A cancel can end Claude while the question is still being written, and that write must then throw instead of
    // killing Umi with SIGPIPE.
    func start() throws {
        if fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == -1 {
            logger.error("Writing to a stopped Claude could not be made safe, so Claude is not started")
            throw BrainError.didNotStart(.claude)
        }
        try process.run()
    }

    func ask(_ question: BrainQuestion) async throws -> AsyncLineSequence<FileHandle.AsyncBytes> {
        let lines = try await send { try ClaudeMessage(for: question) }
        let earlier = question.earlierExchanges.count
        let previous = question.previousChatExchanges.count
        logger.notice(
            """
            The message carried \(earlier, privacy: .public) earlier exchanges and \(previous, privacy: .public) \
            of the previous chat
            """
        )
        return lines
    }

    // The page of a 3D model can take minutes, quiet for the first of them, and it is made while the user goes on
    // asking. FileHandle's async bytes read on one actor shared by the app, so a quiet read here would hold up every
    // other answer: this one is read by a handler of its own, as a job's output is.
    func ask(_ request: ModelRequest) async throws -> AsyncStream<String> {
        _ = try await send { try ClaudeMessage(for: request) }
        return JobOutputLines.lines(of: output.fileHandleForReading)
    }

    private func send(
        _ makeMessage: @Sendable () throws -> ClaudeMessage
    ) async throws -> AsyncLineSequence<FileHandle.AsyncBytes> {
        try Task.checkCancellation()
        let message: ClaudeMessage
        do {
            message = try await Self.write(makeMessage, to: input.fileHandleForWriting)
        } catch where Task.isCancelled {
            throw CancellationError()
        }
        let bytes = message.line.count
        let pictures = message.pictureCount
        logger.notice("Sent Claude \(bytes, privacy: .public) bytes with \(pictures, privacy: .public) pictures")
        return output.fileHandleForReading.bytes.lines
    }

    func stop() {
        if process.isRunning {
            process.terminate()
        }
    }

    // While Claude looks something up it sends nothing, so a reader waiting for its next line would not see a cancel
    // until the lookup ends; the process is stopped from the cancel itself instead.
    func stoppingOnCancel<Result>(_ operation: () async throws -> Result) async throws -> Result {
        let process = process
        return try await withTaskCancellationHandler(operation: operation) {
            if process.isRunning {
                process.terminate()
            }
        }
    }

    @concurrent
    private static func write(
        _ makeMessage: @Sendable () throws -> ClaudeMessage,
        to handle: FileHandle
    ) async throws -> ClaudeMessage {
        let message = try makeMessage()
        try Task.checkCancellation()
        try handle.write(contentsOf: message.line)
        try handle.close()
        return message
    }
}
