import Foundation

// What went wrong on the API road. Before the answer reaches the user, each one sends the question over the CLI.
nonisolated enum ClaudeAPIProblem: Error, Equatable {
    enum Kind: String, Sendable {
        case overloaded = "overloaded_error"
        case rateLimit = "rate_limit_error"
        case billing = "billing_error"
        case authentication = "authentication_error"
        case permission = "permission_error"
        case invalidRequest = "invalid_request_error"
        case notFound = "not_found_error"
        case requestTooLarge = "request_too_large"
        case server = "api_error"
        case creditsUsedUp = "credit balance too low"
        case unknown = "unknown"

        // The message is read only to tell used-up credits apart; it is never logged.
        init(type: String?, message: String?) {
            let isAboutCredits = message?.localizedCaseInsensitiveContains("credit balance") == true
            if type == Kind.invalidRequest.rawValue, isAboutCredits {
                self = .creditsUsedUp
            } else {
                self = type.flatMap(Kind.init(rawValue:)) ?? .unknown
            }
        }

        init(_ error: [String: Any]?) {
            self.init(type: error?["type"] as? String, message: error?["message"] as? String)
        }
    }

    case failedOnPurpose
    case cannotConnect(urlErrorCode: Int)
    case slowStart
    case httpError(status: Int, kind: Kind)
    case streamError(Kind)
    case refused
    case endedEarly

    var reason: String {
        switch self {
        case .failedOnPurpose: "the API call failed on purpose (-UmiFailClaudeAPI)"
        case .cannotConnect(let code): "the API could not be reached, URL error \(code)"
        case .slowStart: "the API stream did not start within 5 s"
        case let .httpError(status, kind): "the API answered HTTP \(status), \(kind.rawValue)"
        case .streamError(let kind): "the API stream reported \(kind.rawValue)"
        case .refused: "the API refused the question"
        case .endedEarly: "the API stream ended before the answer"
        }
    }

    // After the first piece of the answer reached the user, a failure ends the answer as a CLI failure does.
    var brainError: BrainError {
        switch self {
        case .cannotConnect, .slowStart: .noInternet
        case .endedEarly: .answerEndedEarly(.claude)
        case .httpError(_, let kind), .streamError(let kind):
            if [.rateLimit, .billing, .creditsUsedUp].contains(kind) {
                .limitReached(.claude)
            } else {
                .failed(.claude)
            }
        case .failedOnPurpose, .refused: .failed(.claude)
        }
    }
}
