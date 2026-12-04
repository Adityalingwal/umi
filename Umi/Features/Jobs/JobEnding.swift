import Foundation

// What the job's stream said about how it ended, read once its output is over.
nonisolated struct JobEnding {
    enum Outcome: Equatable {
        case done(result: String)
        case failed(JobFailure)
    }

    // From an error in an answer of the job's Claude.
    var failure: JobFailure?
    var result: String?
    // From the result that says it ended in an error.
    var errorResultFailure: JobFailure?

    mutating func noteErrorResult(_ failure: JobFailure) {
        let specific = [self.failure, failure].compactMap(\.self).first { $0 != .claudeError }
        errorResultFailure = specific ?? .claudeError
    }

    func outcome(hasReport: Bool, silenceEndedIt: Bool, internetSaysUp: Bool) -> Outcome {
        if let result {
            return hasReport ? .done(result: result) : .failed(.noReport)
        }
        if let errorResultFailure {
            return .failed(errorResultFailure)
        }
        if silenceEndedIt {
            return .failed(internetSaysUp ? .claudeError : .noInternet)
        }
        return .failed(failure ?? .endedEarly)
    }

    // The job ends with a sentence for the voice; any text before it is not that line.
    static func oneLine(_ result: String) -> String {
        let lines = result.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.last { !$0.isEmpty } ?? "The report is in the job's folder."
    }
}
