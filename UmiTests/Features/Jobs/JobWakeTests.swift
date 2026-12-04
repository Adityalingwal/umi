import Foundation
import Testing
@testable import Umi

struct JobWakeTests {
    @Test func aWokenJobTakesUpItsOwnConversationAndNeverAnotherJobs() async throws {
        let root = URL.temporaryDirectory.appending(path: "umi-wake-\(UUID().uuidString)")
        let jobsFolder = root.appending(path: "Jobs")
        let claudeFolder = root.appending(path: "claude-home")
        let tools = root.appending(path: "bin")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let executable = tools.appending(path: "claude")
        try Data().write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let woken = try #require(UUID(uuidString: "ABCD0000-0000-4000-8000-000000000001"))
        let other = try #require(UUID(uuidString: "ABCD1111-0000-4000-8000-000000000002"))
        let chat = UUID()
        let jobs = [other, woken].map { Job(id: $0, name: "Plan", task: "Plan", startedAt: .now, chatID: chat) }
        let otherKept = jobsFolder.appending(path: other.uuidString)
            .appending(path: "\(other.uuidString.lowercased()).jsonl")
        try Self.write("other", to: otherKept)
        let leftByClaude = claudeFolder.appending(path: "projects/some-folder-of-claudes")
            .appending(path: "\(woken.uuidString.lowercased()).jsonl")
        try Self.write("woken", to: leftByClaude)

        let runner = ClaudeJobRunner(
            executable: ClaudeExecutable(fileManager: .default, onlyFolder: tools),
            environment: [:],
            jobsFolder: jobsFolder,
            claudeFolder: claudeFolder
        )
        let named = try #require(JobReference.job(JobReference.of(jobs[1], among: jobs), in: jobs))
        let launch = try await runner.wakeLaunch(jobID: named.id)

        let wokenKept = jobsFolder.appending(path: woken.uuidString)
            .appending(path: "\(woken.uuidString.lowercased()).jsonl")
        let resume = try #require(launch.arguments.firstIndex(of: "--resume"))
        #expect(launch.arguments[resume + 1] == wokenKept.path)
        #expect(try String(contentsOf: wokenKept, encoding: .utf8) == "woken")
        #expect(!FileManager.default.fileExists(atPath: leftByClaude.path))
        #expect(!launch.arguments.contains("--session-id"))
        let otherIDs = [other.uuidString, other.uuidString.lowercased()]
        #expect(launch.arguments.allSatisfy { argument in otherIDs.allSatisfy { !argument.contains($0) } })
        #expect(launch.workFolder == runner.workFolder(jobID: woken))
        #expect(try String(contentsOf: otherKept, encoding: .utf8) == "other")
        try FileManager.default.removeItem(at: root)
    }

    private static func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data(text.utf8).write(to: file)
    }
}
