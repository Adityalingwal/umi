import Foundation
import OSLog

struct AnswerReader {
    private enum Form {
        case undecided
        case spoken
        case drawing
        // One line asking for a 3D model; the model itself comes from a second call once the answer has ended.
        case model
    }

    private static let svgOpening = "<svg"

    private let voice: SpokenAnswer
    private let pointing: Pointing?
    private let picture: ScreenPicture
    private let board: Board
    private let jobs: ChatJobs
    private let filesForJob: [JobUserFile]
    // Only an answer to a question that offered the front window's document may ask for it.
    private let mayAskForDocument: Bool
    private let written: (String, [AnswerSource]) -> Void
    private let modelAnswer: ModelAnswer?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private var form = Form.undecided
    private var undecidedText = ""
    private var rawText = ""
    private var nameTags = ChatNameTagReader()
    private var nextStepTags = NextStepTagReader()
    private var wasCut = false
    private var newChatTags = NewChatTagReader()
    // Not when the brain cut the answer at its length limit, nor beside a job tag.
    private var mayStartNewChat = true
    private var sourceTags = SourceTagReader()
    private var documentTags = DocumentTagReader()
    private var jobTags = JobTagReader()
    private var tags = MarkTagParser()
    private var addresses = SpokenAddressFilter()
    private var drawing = DrawingReader()
    private var drawingSpokenText = ""
    private var modelText = ""
    // A kept drawing the answer shows again once its sentence is said.
    private var replaying: SavedDrawing?
    private var regions = DrawingRegions()
    private var readText = ""

    var arrivedText: String {
        if case .drawing = form {
            return drawingSpokenText
        }
        if case .model = form {
            return drawingSpokenText
        }
        var rest = tags
        return rest.finish().reduce(into: readText) { text, part in
            if case .text(let piece) = part {
                text += piece
            }
        }
    }

    private var chatID: UUID {
        jobs.chatID
    }

    var sources: [AnswerSource] {
        sourceTags.sources
    }

    // The name the answer gave its chat, whether or not one was asked for.
    var chatName: String? {
        nameTags.name
    }

    // The follow-up questions the answer wrote, none when the brain cut the answer; shown only once the answer ended as
    // it should, and never spoken or saved.
    var nextSteps: [String] {
        wasCut ? [] : nextStepTags.steps
    }

    // The new chat the answer asked for, acted on only once the answer has ended as it should.
    var newChatRequest: NewChatRequest? {
        mayStartNewChat ? newChatTags.request : nil
    }

    // Whole chat-name tags beside the document-needed tag still let the answer ask for the document; a name tag
    // never closed does not.
    var asksForDocument: Bool {
        mayAskForDocument && ChatNameTagReader.removingTags(from: rawText)
            .flatMap(NextStepTagReader.removingTags).map(DocumentTagReader.isWholeAnswer) == true
    }

    init(
        voice: SpokenAnswer,
        pointing: Pointing?,
        picture: ScreenPicture,
        board: Board,
        jobs: ChatJobs,
        filesForJob: [JobUserFile],
        mayAskForDocument: Bool,
        modelAnswer: ModelAnswer? = nil,
        written: @escaping (String, [AnswerSource]) -> Void
    ) {
        self.voice = voice
        self.pointing = pointing
        self.picture = picture
        self.board = board
        self.jobs = jobs
        self.filesForJob = filesForJob
        self.mayAskForDocument = mayAskForDocument
        self.modelAnswer = modelAnswer
        self.written = written
    }

    mutating func read(_ answer: AsyncThrowingStream<String, any Error>) async throws {
        do {
            var isFirstPiece = true
            do {
                for try await piece in answer {
                    try Task.checkCancellation()
                    if isFirstPiece {
                        isFirstPiece = false
                        logger.notice("The brain's first text arrived")
                    }
                    rawText += piece
                    try route(piece)
                }
            } catch is BrainAnswerCut {
                mayStartNewChat = false
                wasCut = true
                logger.notice("The brain cut the answer at its length limit, so it starts no new chat")
            }
            try Task.checkCancellation()
            try finishTagReaders()
            AnswerTagLog.sources(sourceTags)
            let nameTagCount = nameTags.tagCount
            if nameTagCount > 0 {
                logger.notice("Chat-name tags taken out of the answer: \(nameTagCount, privacy: .public)")
            }
            AnswerTagLog.newChat(newChatTags)
            AnswerTagLog.nextSteps(nextStepTags)
            if documentTags.tagCount > 0, !DocumentTagReader.isWholeAnswer(rawText) {
                logger.notice("A document-needed tag that was not the whole answer was taken out")
            }
            await actOnJobTag()
            try Task.checkCancellation()
            try await finish()
        } catch {
            if !Task.isCancelled, !(error is CancellationError) {
                board.fail(atPiece: voice.pieceCount)
            }
            throw error
        }
    }

    // Each reader takes its tags out of what the one before it let through.
    private mutating func through(_ afterName: String) -> String {
        documentTags.add(jobTags.add(sourceTags.add(newChatTags.add(nextStepTags.add(afterName)))))
    }

    // Each reader's last held text goes on through the readers after it.
    private mutating func finishTagReaders() throws {
        try add(through(nameTags.finish()))
        try add(documentTags.add(jobTags.add(sourceTags.add(newChatTags.add(nextStepTags.finish())))))
        try add(documentTags.add(jobTags.add(sourceTags.add(newChatTags.finish()))))
        try add(documentTags.add(jobTags.add(sourceTags.finish())))
        try add(documentTags.add(jobTags.finish()))
        try add(documentTags.finish())
    }

    private mutating func add(_ piece: String) throws {
        switch form {
        case .undecided:
            undecidedText += piece
            let opening = undecidedText.drop(while: \.isWhitespace)
            guard let first = opening.first, !Self.mayBecomeSVGOpening(opening),
                  !ModelHeader.mayBecomeOpening(opening) else { return }
            let text = undecidedText
            undecidedText = ""
            if ModelHeader.isOpening(opening) {
                form = .model
                modelText = text
                logger.notice("The answer asks for a 3D model")
            // An SVG with no first line is a drawing that cannot be read, never words for the voice.
            } else if first == "{" || opening.hasPrefix(Self.svgOpening) {
                form = .drawing
                logger.notice("The answer is a drawing")
                board.expectDrawing(forChat: chatID)
                try readDrawing(text)
            } else {
                form = .spoken
                readSpoken(text)
            }
        case .spoken:
            readSpoken(piece)
        case .drawing:
            try readDrawing(piece)
        case .model:
            modelText += piece
        }
    }

    private static func mayBecomeSVGOpening(_ opening: Substring) -> Bool {
        opening.count < svgOpening.count && svgOpening.hasPrefix(opening)
    }

    private mutating func finish() async throws {
        switch form {
        case .undecided where asksForDocument:
            logger.notice("The answer asks for the front window's document")
        case .undecided:
            endWithoutWords()
        case .spoken:
            for part in tags.finish() {
                read(part)
            }
            speak(addresses.finish())
            pointing?.answerTextEnded()
            voice.endText()
        case .drawing:
            try drawing.end()
            try useReadyLines()
            board.endReading()
            voice.endText()
        case .model:
            try await playModel()
        }
    }

    // An answer of only document tags that gets no document, as in the second ask, gets Umi's own line, not silence.
    private mutating func endWithoutWords() {
        if documentTags.tagCount > 0 {
            logger.notice("A document-needed tag came with no document to send")
            readText = UmiLine.documentNotRead
            voice.speak(readText)
            written(readText, sources)
        }
        voice.endText()
    }

    private mutating func readSpoken(_ text: String) {
        for part in tags.add(text) {
            read(part)
        }
    }

    private mutating func read(_ part: MarkTagParser.Part) {
        switch part {
        case .text(let text):
            readSpokenText(text)
        case let .nameStart(location, label):
            pointing?.aim(at: location, label: label, pictureWidth: picture.width, pictureHeight: picture.height)
        case .dropped(let problem):
            logger.notice("Location data was dropped: \(String(describing: problem), privacy: .public)")
        }
    }

    // The chat shows the words as the brain wrote them; only the voice leaves web addresses out.
    private mutating func readSpokenText(_ text: String) {
        guard !text.isEmpty else { return }
        readText += text
        speak(addresses.add(text))
        written(readText, sources)
    }

    private func speak(_ text: String) {
        guard !text.isEmpty else { return }
        voice.stream(text)
    }
}

// In its own extension, so the struct's body stays within SwiftLint's length limit.
extension AnswerReader {
    // The steps go to the board and the voice as a kept drawing's do: each step shows as its sentence is spoken.
    private mutating func playModel() async throws {
        let header = try ModelHeader.decode(modelText)
        guard let modelAnswer else { throw ModelError.failed(title: header.title) }
        let sentences = try await modelAnswer.sentences(for: header, picture: picture, forChat: chatID)
        try Task.checkCancellation()
        for sentence in sentences {
            board.add(DrawingStep(say: sentence, markup: ""), piece: voice.pieceCount)
            say(sentence)
        }
        board.endReading()
        voice.endText()
    }

    private mutating func readDrawing(_ text: String) throws {
        try drawing.add(text)
        try useReadyLines()
        let footer = drawing.takeFooter()
        if !footer.isEmpty {
            regions.bodyEnded()
            try add(through(nameTags.add(footer)))
        }
    }

    private mutating func useReadyLines() throws {
        while let line = try drawing.nextLine() {
            switch line {
            case .newDrawing(let title):
                board.open(title, forChat: chatID)
                regions.bodyBegins()
            case let .edit(title, base):
                try board.edit(title, of: base, forChat: chatID)
                regions.bodyBegins()
            case .reopen(let title):
                replaying = try board.reopen(title, forChat: chatID)
            case .definitions(let markup):
                board.addDefinitions(markup)
            case .step(let step):
                board.add(step, piece: voice.pieceCount)
                say(step.say)
            case .say(let sentence):
                say(sentence)
                if let kept = replaying {
                    DrawingPlayback(board: board, voice: voice).play(kept)
                    replaying = nil
                }
            }
        }
    }

    private mutating func say(_ sentence: String) {
        voice.speak(sentence)
        drawingSpokenText += drawingSpokenText.isEmpty ? sentence : " " + sentence
        written(drawingSpokenText, sources)
    }

    // The SVG of a drawing is drawing data: no answer tag inside it (a new chat, a job, a name) is ever read as one.
    // Only the text before it, up to the first line, and after it goes through the tag readers.
    // Until the first line has decoded as a drawing or an edit, the tag readers get the text a line at a time, so the
    // rest of a chunk can go to the SVG with nothing held back by them.
    private mutating func route(_ piece: String) throws {
        var rest = Substring(piece)
        while !rest.isEmpty {
            guard regions.isInHead, !isSpoken else {
                if regions.isInBody {
                    try readBody(String(rest))
                } else {
                    try add(through(nameTags.add(String(rest))))
                }
                return
            }
            let end = rest.firstIndex(of: "\n").map { rest.index(after: $0) } ?? rest.endIndex
            try add(through(nameTags.add(String(rest[..<end]))))
            rest = rest[end...]
        }
    }

    private var isSpoken: Bool {
        if case .spoken = form { true } else { false }
    }

    private mutating func readBody(_ text: String) throws {
        let footer = try drawing.add(text)
        try useReadyLines()
        guard drawing.isBodyClosed else { return }
        regions.bodyEnded()
        if !footer.isEmpty {
            try add(through(nameTags.add(footer)))
        }
    }

    // The job tag is never spoken: Umi says the brain's line once it was done, or why nothing was done.
    private mutating func actOnJobTag() async {
        jobTags.problems.forEach { logger.notice("A job tag was dropped: \(String(describing: $0), privacy: .public)") }
        guard newChatTags.tagCount == 0 || (jobTags.ask == nil && jobTags.problems.isEmpty) else {
            mayStartNewChat = false
            logger.notice("A job tag and a new-chat tag came in one answer, so neither acts")
            return
        }
        guard let ask = jobTags.ask else { return }
        guard case .drawing = form else {
            guard let line = await line(after: ask), !Task.isCancelled else { return }
            form = .spoken
            readText += readText.isEmpty ? line : " " + line
            voice.speak(line)
            written(readText, sources)
            return
        }
        logger.notice("A job tag in a drawing answer was dropped")
    }

    private func line(after ask: JobAsk) async -> String? {
        switch ask {
        case .start(let request):
            return await jobs.start(request, offering: filesForJob).line
        case .stop:
            logger.notice("The answer asks to stop the job")
            return ask.line(after: jobs.stop() ? .done : .noJobRunning)
        case .message(let message, _):
            logger.notice("The answer asks to pass a message to the job")
            return ask.line(after: await jobs.send(message))
        }
    }
}
