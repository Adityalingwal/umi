import OSLog

struct AnswerReader {
    private enum Form {
        case undecided
        case spoken
        case drawing
        case documentNeeded
    }

    private static let documentNeededTag = "<document-needed>"

    private let voice: SpokenAnswer
    private let pointing: Pointing?
    private let picture: ScreenPicture
    private let board: Board
    private let jobs: Jobs
    private let filesForJob: [JobUserFile]
    // Only an answer to a question that offered the front window's document may ask for it.
    private let mayAskForDocument: Bool
    private let written: (String, [AnswerSource]) -> Void
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private var form = Form.undecided
    private var undecidedText = ""
    private var sourceTags = SourceTagReader()
    private var jobTags = JobTagReader()
    private var tags = MarkTagParser()
    private var addresses = SpokenAddressFilter()
    private var drawing = DrawingReader()
    private var drawingSpokenText = ""
    private var readText = ""

    var arrivedText: String {
        if case .drawing = form {
            return drawingSpokenText
        }
        var rest = tags
        return rest.finish().reduce(into: readText) { text, part in
            if case .text(let piece) = part {
                text += piece
            }
        }
    }

    var sources: [AnswerSource] {
        sourceTags.sources
    }

    var asksForDocument: Bool {
        form == .documentNeeded && mayAskForDocument
    }

    init(
        voice: SpokenAnswer,
        pointing: Pointing?,
        picture: ScreenPicture,
        board: Board,
        jobs: Jobs,
        filesForJob: [JobUserFile],
        mayAskForDocument: Bool,
        written: @escaping (String, [AnswerSource]) -> Void
    ) {
        self.voice = voice
        self.pointing = pointing
        self.picture = picture
        self.board = board
        self.jobs = jobs
        self.filesForJob = filesForJob
        self.mayAskForDocument = mayAskForDocument
        self.written = written
    }

    mutating func read(_ answer: AsyncThrowingStream<String, any Error>) async throws {
        do {
            var isFirstPiece = true
            for try await piece in answer {
                try Task.checkCancellation()
                if isFirstPiece {
                    isFirstPiece = false
                    logger.notice("The brain's first text arrived")
                }
                try add(jobTags.add(sourceTags.add(piece)))
            }
            try Task.checkCancellation()
            try add(jobTags.add(sourceTags.finish()))
            try add(jobTags.finish())
            logSources()
            await actOnJobTag()
            try Task.checkCancellation()
            try finish()
            guard !asksForDocument else { return }
            board.answerRead()
        } catch {
            board.fail()
            throw error
        }
    }

    private mutating func add(_ piece: String) throws {
        switch form {
        case .undecided:
            undecidedText += piece
            let start = undecidedText.drop { $0.isWhitespace }
            guard let first = start.first else { return }
            if start.count < Self.documentNeededTag.count, Self.documentNeededTag.hasPrefix(start) {
                return
            }
            let text = undecidedText
            undecidedText = ""
            if start.hasPrefix(Self.documentNeededTag) {
                form = .documentNeeded
                logger.notice("The answer asks for the front window's document")
            } else if first == "{" {
                form = .drawing
                logger.notice("The answer is a drawing")
                board.expectDrawing()
                try readDrawing(text)
            } else {
                form = .spoken
                readSpoken(text)
            }
        case .spoken:
            readSpoken(piece)
        case .drawing:
            try readDrawing(piece)
        case .documentNeeded:
            break
        }
    }

    private mutating func finish() throws {
        switch form {
        case .undecided:
            voice.endText()
        case .spoken:
            for part in tags.finish() {
                read(part)
            }
            speak(addresses.finish())
            pointing?.answerTextEnded()
            voice.endText()
        case .drawing:
            drawing.end()
            try useReadyLines()
            board.endReading()
            voice.endText()
        case .documentNeeded where mayAskForDocument:
            break
        case .documentNeeded:
            logger.notice("A document-needed tag came with no document to send, so it was dropped")
            voice.endText()
        }
    }

    // The job tag is never spoken: Umi says the brain's line once it was done, or why nothing was done.
    private mutating func actOnJobTag() async {
        jobTags.problems.forEach { logger.notice("A job tag was dropped: \(String(describing: $0), privacy: .public)") }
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

    private mutating func readDrawing(_ text: String) throws {
        drawing.add(text)
        try useReadyLines()
    }

    private mutating func useReadyLines() throws {
        while let line = try drawing.nextLine() {
            switch line {
            case .newDrawing(let title):
                board.open(title)
            case .edit(let title):
                try board.edit(title)
            case .reopen:
                try board.reopen()
            case let .part(say, marks, removedIDs):
                try board.add(marks, removing: removedIDs)
                voice.speak(say)
                drawingSpokenText += drawingSpokenText.isEmpty ? say : " " + say
                written(drawingSpokenText, sources)
            }
        }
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

    private func logSources() {
        let named = sourceTags.tagCount
        let shown = sourceTags.sources.count
        let dropped = sourceTags.droppedCount
        guard named > 0 || dropped > 0 else { return }
        logger.notice("The answer named \(named, privacy: .public) sources; \(shown, privacy: .public) show as chips")
        if dropped > 0 {
            logger.notice("Source tags dropped as never closed: \(dropped, privacy: .public)")
        }
    }
}
