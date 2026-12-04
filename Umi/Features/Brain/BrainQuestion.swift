import Foundation

nonisolated struct BrainQuestion: Sendable {
    let text: String
    // The chat it was asked in.
    let chatID: UUID
    // The memory, built when the question was asked, or the line that it is off.
    let memoryText: String
    let screenJPEG: Data
    let screenWidth: Int
    let screenHeight: Int
    let earlierExchanges: [Exchange]
    // Only for a chat the 30-minute rule started: the last exchanges of the chat before it.
    let previousChatExchanges: [Exchange]
    let boardBrief: String?
    let jobBrief: String?
    // The titles of the 3D models still being built in this chat.
    let modelBrief: String?
    let userMark: UserMark?
    let givenFiles: [GivenFile]
    // Only on the API road, where a given file's text is read from the cache while the request before it is unchanged:
    // the exchange of the window (the carried ones first, then the chat's own) whose user turn holds it,
    // or nil for this question's own turn.
    var filesExchange: Int?
    // Where the window of exchanges starts in the chat's whole sequence (BrainWindow.start): the Claude CLI's kept
    // process and Codex's kept thread go on only while this stays as it was.
    var windowStart = 0
    // Only for a spoken question: a typed one has no key-down at which the front window was noted.
    var frontDocument: FrontDocument?
    // Only while the question's chat has no name, neither from the brain nor from the user.
    let asksForChatName: Bool
    // Only for a chat started from a note the brain wrote from an earlier chat.
    var chatNote: String?
    // Only while the "Suggest next steps" switch in Settings is on.
    var asksForNextSteps = false
    var askedAt = Date()

    var screenSizeText: String {
        "The screen picture is \(screenWidth) by \(screenHeight) pixels."
    }

    var dateText: String {
        "Today is \(Self.dayAndTime(askedAt)) local time (\(TimeZone.current.identifier))."
    }

    // The prompt's part on naming the chat looks for this line.
    var chatNameText: String? {
        asksForChatName ? "This chat has no name yet." : nil
    }

    // Not part of the system prompt, which a running Claude or Codex keeps from its start: with the switch off, nothing
    // about next steps is ever sent.
    var nextStepsText: String? {
        asksForNextSteps ? UmiPrompt.nextSteps : nil
    }

    // After the pictures, in this order, on every road.
    var closingLines: [String] {
        let lines: [String?] = [
            screenSizeText, givenPicturesText, userMark?.text, frontDocument?.line, chatNameText, nextStepsText,
            dateText, text
        ]
        return lines.compactMap(\.self)
    }

    var documentTexts: [String] {
        givenFileTexts + [frontDocument?.documentText].compactMap(\.self)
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

    // The texts of the given files in the order they are sent, on every road.
    var givenFileTexts: [String] {
        givenFiles.compactMap(\.documentText)
    }

    // Before the pictures on the API road, where the memory, the note, the earlier exchanges and the given files are
    // not part of the new turn's own words: the briefs, then the front window's document.
    var currentTurnTexts: [String] {
        [boardBrief, jobBrief, modelBrief].compactMap(\.self) + [frontDocument?.documentText].compactMap(\.self)
    }

    // Before the pictures, in this order, for the first question of a Claude CLI process or a Codex thread.
    var contextTexts: [String] {
        [memoryText, previousChatExchangesText, chatNoteText, earlierExchangesText, boardBrief, jobBrief, modelBrief]
            .compactMap(\.self) + documentTexts
    }

    // How many exchanges the window holds, the carried ones and the chat's own.
    var windowExchanges: Int {
        previousChatExchanges.count + earlierExchanges.count
    }

    // Before the pictures, in this order, for a conversation that already holds the earlier exchanges: the memory and
    // the note only when they changed (see KeptContext), the briefs and the front document each time.
    func laterContextTexts(sending changes: KeptContext.Changes) -> [String] {
        let first = [changes.memory ? memoryText : nil, changes.note ? chatNoteText : nil]
        return first.compactMap(\.self) + [boardBrief, jobBrief, modelBrief].compactMap(\.self)
            + [frontDocument?.documentText].compactMap(\.self)
    }

    var chatNoteText: String? {
        chatNote.map { note in
            "This chat started from a note you wrote from an earlier chat, with what this chat needs from it:\n\n"
                + note
        }
    }

    private var earlierExchangesText: String? {
        Self.text(
            of: earlierExchanges,
            under: "Earlier in this conversation, oldest first, each with the local day and time it was asked:"
        )
    }

    private var previousChatExchangesText: String? {
        Self.text(
            of: previousChatExchanges,
            under: """
            The last exchanges of the previous chat, before this new chat started, oldest first, each with the local \
            day and time it was asked:
            """
        )
    }

    // Each with its day and time, so talk from days ago is not taken as fresh.
    private static func text(of exchanges: [Exchange], under heading: String) -> String? {
        guard !exchanges.isEmpty else { return nil }
        let turns = exchanges.map { "[\(dayAndTime($0.askedAt))]\nUser: \($0.question)\nUmi: \($0.answer)" }
        return ([heading] + turns).joined(separator: "\n\n")
    }

    static func dayAndTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "EEEE, d MMMM yyyy, HH:mm"
        return formatter.string(from: date)
    }
}
