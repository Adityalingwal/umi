// The readers that take an answer's tags out after the chat name's, each from what the one before let through: the
// next steps, then the memory's remember tags, the new chat, the sources, the background job and the document tag.
nonisolated struct AnswerTagChain {
    var nextSteps = NextStepTagReader()
    var memory = MemoryTagReader()
    var newChat = NewChatTagReader()
    var sources = SourceTagReader()
    var document = DocumentTagReader()
    var jobs = BackgroundTagReader()

    mutating func add(_ piece: String) -> String {
        document.add(jobs.add(sources.add(newChat.add(memory.add(nextSteps.add(piece))))))
    }

    // Each reader's last held text goes on through the readers after it.
    mutating func finish() -> [String] {
        [
            document.add(jobs.add(sources.add(newChat.add(memory.add(nextSteps.finish()))))),
            document.add(jobs.add(sources.add(newChat.add(memory.finish())))),
            document.add(jobs.add(sources.add(newChat.finish()))),
            document.add(jobs.add(sources.finish())),
            document.add(jobs.finish()),
            document.finish()
        ]
    }
}
