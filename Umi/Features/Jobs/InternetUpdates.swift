import Foundation
import Network

// Where the Mac's network status comes from: each update says whether the internet is there.
nonisolated enum InternetUpdates {
    // The Mac's own status, from Apple's Network framework; its first update is the status at that moment.
    static func system() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let watching = Task {
                for await path in NWPathMonitor() {
                    continuation.yield(path.status == .satisfied)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in watching.cancel() }
        }
    }

    static func atLaunch(defaults: UserDefaults) -> AsyncStream<Bool> {
        #if DEBUG
        if let path = defaults.string(forKey: "UmiInternetFile") {
            return standIn(file: URL(filePath: path))
        }
        #endif
        return system()
    }

    #if DEBUG
    // A proof's stand-in for the Mac's status: each line of the file, "up" or "down", is one update, and the last
    // line at launch is the first. Everything after this source is the code the real status feeds.
    private static func standIn(file: URL) -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let watching = Task {
                var seen: Int?
                while !Task.isCancelled {
                    let lines = await statuses(in: file)
                    if let before = seen {
                        lines.dropFirst(before).forEach { continuation.yield($0) }
                    } else {
                        continuation.yield(lines.last ?? true)
                    }
                    seen = lines.count
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
            continuation.onTermination = { _ in watching.cancel() }
        }
    }

    // A file that is not there has no lines.
    @concurrent
    private static func statuses(in file: URL) async -> [Bool] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) == "up" }
    }
    #endif
}
