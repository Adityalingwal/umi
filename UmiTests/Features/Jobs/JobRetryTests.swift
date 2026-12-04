import Foundation
import Testing
@testable import Umi

struct JobRetryTests {
    @Test func umisOwnRetryHappensOnceAndNeverInALoop() {
        var job = Job(id: UUID(), name: "Trip", task: "Plan a trip.", startedAt: .now)
        job.keepsConversation = true

        #expect(job.decide(after: .claudeError, internetSaysUp: true) == .retry)
        job.carryOn(because: .retry)
        #expect(job.decide(after: .claudeError, internetSaysUp: true) == .end)

        // A wait for the internet in between does not give the retry back, nor does the carry-on after it.
        job.carryOn(because: .retry)
        #expect(job.decide(after: .noInternet, internetSaysUp: false) == .waitForInternet)
        job.carryOn(because: .internetBack)
        #expect(job.decide(after: .endedEarly, internetSaysUp: true) == .end)
        #expect(job.decide(after: .noInternet, internetSaysUp: true) == .end)

        // Only the user gives it back.
        job.carryOn(because: .tryAgain)
        #expect(job.decide(after: .noReport, internetSaysUp: true) == .retry)
        job.carryOn(because: .retry)
        #expect(job.decide(after: .noReport, internetSaysUp: true) == .end)
    }
}
