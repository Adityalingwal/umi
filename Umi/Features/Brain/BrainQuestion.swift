import Foundation

nonisolated struct BrainQuestion: Sendable {
    let text: String
    let screenJPEG: Data
    let screenWidth: Int
    let screenHeight: Int
    let earlierExchanges: [Exchange]
    let boardBrief: String?
    let jobBrief: String?
    let userMark: UserMark?
    let givenFiles: [GivenFile]
    // Only for a spoken question: a typed one has no key-down at which the front window was noted.
    var frontDocument: FrontDocument?
    let askedAt = Date()

    var screenSizeText: String {
        "The screen picture is \(screenWidth) by \(screenHeight) pixels."
    }

    var dateText: String {
        "Today is \(Self.dayAndTime(askedAt)) local time (\(TimeZone.current.identifier))."
    }

    // After the pictures, in this order, on every road.
    var closingLines: [String] {
        [screenSizeText, givenPicturesText, userMark?.text, frontDocument?.line, dateText, text].compactMap(\.self)
    }

    var documentTexts: [String] {
        givenFiles.compactMap(\.documentText) + [frontDocument?.documentText].compactMap(\.self)
    }

    var givenPictures: [Data] {
        givenFiles.compactMap(\.pictureJPEG)
    }

    // The given pictures come in this order right after the screen picture.
    var givenPicturesText: String? {
        let names = givenFiles.filter { $0.pictureJPEG != nil }.map { "\"\($0.name)\"" }
        switch names.count {
        case 0: return nil
        case 1: return "The second picture is a picture the user gave, \(names[0])."
        default:
            return "The pictures after the screen picture are pictures the user gave, in order: "
                + names.joined(separator: ", ") + "."
        }
    }

    // Each with its day and time, so talk from days ago is not taken as fresh.
    var earlierExchangesText: String? {
        guard !earlierExchanges.isEmpty else { return nil }
        let turns = earlierExchanges.map { "[\(Self.dayAndTime($0.askedAt))]\nUser: \($0.question)\nUmi: \($0.answer)" }
        let heading = "Earlier in this conversation, oldest first, each with the local day and time it was asked:"
        return ([heading] + turns).joined(separator: "\n\n")
    }

    private static func dayAndTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "EEEE, d MMMM yyyy, HH:mm"
        return formatter.string(from: date)
    }
}
