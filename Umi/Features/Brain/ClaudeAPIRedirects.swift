import Foundation

nonisolated final class ClaudeAPIRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    // A redirect would send the question, its pictures and the key to another address. Following none
    // leaves the redirect answer itself, which falls back like any other answer that is not 200.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
