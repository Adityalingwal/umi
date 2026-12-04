import Foundation

// The exchanges the brain is given from one chat, by the rule of spec #170: the carried exchanges and the chat's own
// finished ones form one sequence of n; all of it goes while n is under 40, then the oldest 20 leave at once, so the
// start only moves every 20 exchanges. Worked out from the saved chat alone, so a relaunch never moves it.
nonisolated struct BrainWindow: Sendable {
    private static let limit = 40
    private static let step = 20

    // Where the window starts in the whole sequence, counting from 0.
    let start: Int
    // Every exchange of the sequence, kept or not.
    let count: Int
    // What the window keeps, split back into the carried exchanges and the chat's own.
    let carried: [Exchange]
    let own: [Exchange]

    init(carried allCarried: [Exchange], own allOwn: [Exchange]) {
        count = allCarried.count + allOwn.count
        start = Self.start(of: count)
        carried = Array(allCarried.dropFirst(start))
        own = Array(allOwn.dropFirst(max(0, start - allCarried.count)))
    }

    private static func start(of count: Int) -> Int {
        count < limit ? 0 : step * (count / step) - step
    }
}
