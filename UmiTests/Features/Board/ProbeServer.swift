import Foundation
import Network
import Synchronization

// A server on this Mac that answers every request and counts every connection made to it, with the headers that let
// any page read what it sends. Anything a test page sends out that reaches it is counted here.
nonisolated final class ProbeServer: Sendable {
    private let counted = Atomic(0)
    private let requests = Mutex<[String]>([])

    // The first line of each request that came, to say what reached the server when something did.
    var requestLines: [String] {
        requests.withLock { $0 }
    }

    var connections: Int {
        counted.load(ordering: .relaxed)
    }

    private let listener: NWListener

    init() throws {
        listener = try NWListener(using: .tcp)
    }

    func start() async throws -> UInt16 {
        listener.newConnectionHandler = { [self] connection in
            counted.add(1, ordering: .relaxed)
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                let line = data.flatMap { String(bytes: $0, encoding: .utf8) }?.split(separator: "\r\n").first
                self.requests.withLock { $0.append(line.map(String.init) ?? "no request line") }
                let body = "<html><body>reached</body></html>"
                let head = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nAccess-Control-Allow-Origin: *\r\n"
                    + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
        return try await withCheckedThrowingContinuation { continuation in
            let isResumed = Atomic(false)
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    if !isResumed.exchange(true, ordering: .relaxed), let port = listener.port?.rawValue {
                        continuation.resume(returning: port)
                    }
                case .failed(let error):
                    if !isResumed.exchange(true, ordering: .relaxed) {
                        continuation.resume(throwing: error)
                    }
                default:
                    break
                }
            }
            listener.start(queue: .global())
        }
    }

    func stop() {
        listener.cancel()
    }
}
