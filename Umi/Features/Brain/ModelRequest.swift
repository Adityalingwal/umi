import Foundation

// What the second call of a 3D model gets: the first call's title and brief, and the question's screen picture.
nonisolated struct ModelRequest: Sendable {
    let title: String
    let brief: String
    let screenJPEG: Data
    let screenWidth: Int
    let screenHeight: Int

    var lines: [String] {
        ["The screen picture is \(screenWidth) by \(screenHeight) pixels.", "Title: \(title)", "Brief: \(brief)"]
    }
}
