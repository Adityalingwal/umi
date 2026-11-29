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
    let askedAt = Date()

    var screenSizeText: String {
        "The screen picture is \(screenWidth) by \(screenHeight) pixels."
    }

    var dateText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "EEEE, d MMMM yyyy, HH:mm"
        return "Today is \(formatter.string(from: askedAt)) local time (\(TimeZone.current.identifier))."
    }

    // After the pictures, in this order, on every road.
    var closingLines: [String] {
        [screenSizeText, givenPicturesText, userMark?.text, dateText, text].compactMap(\.self)
    }

    var givenDocumentTexts: [String] {
        givenFiles.compactMap(\.documentText)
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

    var earlierExchangesText: String? {
        guard !earlierExchanges.isEmpty else { return nil }
        let turns = earlierExchanges.map { "User: \($0.question)\nUmi: \($0.answer)" }
        return (["Earlier in this conversation, oldest first:"] + turns).joined(separator: "\n\n")
    }
}
