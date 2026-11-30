import Foundation

// A question's answer in the question's own chat: written as it arrives, a failure line under it, and whether the user
// sees one.
struct ChatAnswers {
    enum Ending {
        case questionGone
        case noAnswer
        case failureLine
        case kept(answer: ChatMessage, messageCount: Int)

        // The question stays unanswered, so its files may wait again.
        var isUnanswered: Bool {
            switch self {
            case .noAnswer, .failureLine: true
            case .questionGone, .kept: false
            }
        }
    }

    let shelf: ChatShelf

    // True when the chat changed.
    func write(_ text: String, sources: [AnswerSource], to question: QuestionPlace) -> Bool {
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, let index = index(of: question) else { return false }
        var isWritten = false
        shelf.change(question.chatID) { messages in
            let answerIndex = index + 1
            if answerIndex < messages.endIndex, messages[answerIndex].isAnswer {
                guard messages[answerIndex].text != answer || messages[answerIndex].sources != sources else { return }
                messages[answerIndex].text = answer
                messages[answerIndex].sources = sources
            } else {
                messages.insert(ChatMessage(
                    id: UUID(), author: .umi, text: answer, time: .now, way: messages[index].way, isFailureLine: false,
                    files: [], sources: sources
                ), at: answerIndex)
            }
            isWritten = true
        }
        return isWritten
    }

    func addFailureLine(_ line: String, under question: QuestionPlace) {
        guard let index = index(of: question) else { return }
        shelf.change(question.chatID) { messages in
            var lineIndex = index + 1
            if lineIndex < messages.endIndex, messages[lineIndex].author == .umi, messages[lineIndex].madeFiles == nil {
                lineIndex += 1
            }
            messages.insert(ChatMessage(
                id: UUID(), author: .umi, text: line, time: .now, way: .typed, isFailureLine: true, files: []
            ), at: lineIndex)
        }
    }

    // An answer the user sees, not a failure line; it is kept when the question ends.
    func hasAnswer(to question: QuestionPlace) -> Bool {
        guard let index = index(of: question), let messages = shelf.messages(of: question.chatID) else { return false }
        return index + 1 < messages.endIndex && messages[index + 1].isAnswer
    }

    // A question with no answer text is taken out of its chat; one with an answer or a failure line stays. The
    // pictures a question with no answer kept go: they wait again, in memory only.
    func end(_ question: QuestionPlace) -> Ending {
        guard let index = index(of: question), let messages = shelf.messages(of: question.chatID) else {
            return .questionGone
        }
        let pictures = messages[index].files.compactMap(\.keptPicture)
        guard index + 1 < messages.endIndex, messages[index + 1].author == .umi,
              messages[index + 1].madeFiles == nil else {
            shelf.change(question.chatID) { $0.remove(at: index) }
            shelf.removeKeptPictures(at: pictures)
            return .noAnswer
        }
        let answer = messages[index + 1]
        guard !answer.isFailureLine else {
            shelf.removeKeptPictures(at: pictures)
            return .failureLine
        }
        return .kept(answer: answer, messageCount: messages.count)
    }

    private func index(of question: QuestionPlace) -> Int? {
        shelf.messages(of: question.chatID)?.firstIndex { $0.id == question.messageID }
    }
}
