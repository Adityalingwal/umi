import Foundation
import OSLog

// Each chat keeps its own drawings for this run; only that chat's questions are told about them or change them.
final class Board {
    private struct ChatDrawings {
        var lastComplete: Drawing?
        var unfinished: Drawing?
    }

    private let content: BoardContent
    private let window: BoardWindow
    // A drawing of an answer still running in a chat that was left goes on for that chat, out of sight.
    private let isCurrentChat: (UUID) -> Bool
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Board")
    private var drawings: [UUID: ChatDrawings] = [:]
    private var draft: DrawingDraft?
    // The chat whose drawing the board holds, or draws now.
    private var chatID: UUID?

    private var lastComplete: Drawing? {
        get { chatID.flatMap { drawings[$0]?.lastComplete } }
        set {
            guard let chatID else { return }
            drawings[chatID, default: ChatDrawings()].lastComplete = newValue
        }
    }

    private var unfinished: Drawing? {
        get { chatID.flatMap { drawings[$0]?.unfinished } }
        set {
            guard let chatID else { return }
            drawings[chatID, default: ChatDrawings()].unfinished = newValue
        }
    }

    init(content: BoardContent, window: BoardWindow, isCurrentChat: @escaping (UUID) -> Bool) {
        self.content = content
        self.window = window
        self.isCurrentChat = isCurrentChat
    }

    var isDrawing: Bool {
        draft != nil
    }

    // The board shows a chat's drawing only while it holds that chat's.
    func brief(forChat chatID: UUID) -> String? {
        let drawings = drawings[chatID]
        return BoardBrief.text(
            unfinished: drawings?.unfinished,
            lastComplete: drawings?.lastComplete,
            isShown: window.isShown && self.chatID == chatID
        )
    }

    func expectDrawing(forChat chatID: UUID) {
        claim(for: chatID)
        guard draft == nil, lastComplete == nil, unfinished == nil else { return }
        open(nil, forChat: chatID)
    }

    func open(_ title: String?, forChat chatID: UUID) {
        claim(for: chatID)
        if var draft, let title, !draft.isEdit, draft.steps.isEmpty {
            draft.title = title
            self.draft = draft
            window.setTitle(title)
            return
        }
        unfinished = nil
        let draft = DrawingDraft(title: title)
        self.draft = draft
        content.startDrawing()
        window.setTitle(draft.title)
        show(forChat: chatID)
        logger.notice("Board opened for a new drawing, Drawing… shows")
    }

    func edit(_ title: String, forChat chatID: UUID) throws {
        let drawings = drawings[chatID]
        guard let base = drawings?.unfinished ?? drawings?.lastComplete else { throw DrawingError.noDiagram }
        claim(for: chatID)
        let source = unfinished == nil ? "the last complete drawing" : "the drawing that was stopped"
        draft = DrawingDraft(title: title, isEdit: true)
        content.startEditing(base)
        window.setTitle(title)
        show(forChat: chatID)
        let count = base.steps.count
        logger.notice("Board edits \(source, privacy: .public): \(count, privacy: .public) steps on the board")
    }

    func reopen(forChat chatID: UUID) throws {
        guard let lastComplete = drawings[chatID]?.lastComplete else { throw DrawingError.noDiagram }
        claim(for: chatID)
        unfinished = nil
        content.show(lastComplete)
        window.setTitle(lastComplete.title)
        show(forChat: chatID)
        let count = lastComplete.steps.count
        logger.notice("Board shows the last complete drawing again: \(count, privacy: .public) steps")
    }

    func add(_ step: DrawingStep) {
        guard draft != nil else { return }
        draft?.add(step)
        let count = draft?.steps.count ?? 0
        logger.notice(
            "Board read step \(count, privacy: .public): \(step.markup.count, privacy: .public) characters"
        )
    }

    func addDefinitions(_ markup: String) {
        draft?.addDefinitions(markup)
    }

    func endReading() {
        draft?.endReading()
    }

    func reveal(sentences count: Int) {
        guard var draft else { return }
        let reveal = draft.reveal(sentences: count)
        self.draft = draft
        if !reveal.isEmpty {
            content.reveal(reveal, replacing: draft.isEdit && reveal.isFirst && !reveal.steps.isEmpty)
            logger.notice(
                """
                Board showed up to step \(draft.revealedSteps, privacy: .public): \
                \(reveal.steps.count, privacy: .public) steps and \(reveal.definitions.count, privacy: .public) \
                definitions added
                """
            )
        }
        if let failsAt = draft.failsAtSentence, count > failsAt {
            end(because: "its failure line started playing")
        }
    }

    func fail() {
        guard draft != nil else { return }
        draft?.fail()
        logger.notice("Board drawing failed; it goes when the failure line starts playing")
    }

    func answerEnded() {
        end(because: "the answer ended before it was complete")
    }

    // Only the answering chat's stopped drawing is forgotten.
    func answerRead(forChat chatID: UUID) {
        guard draft?.isEdit != true, drawings[chatID]?.unfinished != nil else { return }
        drawings[chatID]?.unfinished = nil
        logger.notice("Board forgets the stopped drawing: this answer did not edit it")
    }

    // Clear chat: the brain no longer knows any chat, so a drawing on screen goes too.
    func forget() {
        draft = nil
        drawings = [:]
        chatID = nil
        content.clear()
        window.hide()
        logger.notice("Board forgets every chat's drawings: the chats were cleared")
    }

    // A deleted chat's drawings go; the board closes when it held one of them.
    func forget(chat chatID: UUID) {
        drawings[chatID] = nil
        guard self.chatID == chatID else { return }
        draft = nil
        self.chatID = nil
        content.clear()
        window.hide()
        logger.notice("Board forgets a deleted chat's drawings")
    }

    func stop() {
        end(because: "it was stopped")
    }

    // Another chat was opened: the board hides, and every chat keeps its drawings. A drawing still being drawn goes on
    // for its own chat, out of sight, and shows again if its chat is opened while it draws; an earlier drawing comes
    // back only when asked for in its chat.
    func chatOpened() {
        if let chatID, draft != nil, isCurrentChat(chatID) {
            window.show()
            logger.notice("Board shown again: its drawing's chat was opened while it still draws")
            return
        }
        guard window.isShown else { return }
        window.hide()
        logger.notice("Board hidden: another chat was opened")
    }

    private func show(forChat chatID: UUID) {
        guard isCurrentChat(chatID) else {
            logger.notice("Board kept hidden: its drawing's chat is not the open chat")
            return
        }
        window.show()
    }

    // The board now holds this chat's drawing; the other chats keep theirs. Only one answer runs at a time, so no other
    // chat is drawing.
    private func claim(for chatID: UUID) {
        self.chatID = chatID
    }

    private func end(because reason: String) {
        guard let draft else { return }
        self.draft = nil
        guard draft.isComplete else {
            endIncomplete(draft, because: reason)
            return
        }
        lastComplete = draft.drawing
        unfinished = nil
        logger.notice("Board drawing complete with \(draft.steps.count, privacy: .public) steps")
    }

    // The steps already shown stay on the board and are kept for a correction. With none shown, the board goes back
    // to the last complete drawing, or closes.
    private func endIncomplete(_ draft: DrawingDraft, because reason: String) {
        guard draft.revealedSteps > 0 else {
            restoreLastComplete(because: reason)
            return
        }
        unfinished = draft.shownDrawing
        logger.notice(
            "Board keeps \(draft.revealedSteps, privacy: .public) shown steps (\(reason, privacy: .public))"
        )
    }

    private func restoreLastComplete(because reason: String) {
        if let lastComplete {
            content.show(lastComplete)
            window.setTitle(lastComplete.title)
            logger.notice("Board drawing dropped (\(reason, privacy: .public)); the last complete drawing is back")
        } else {
            content.clear()
            window.hide()
            logger.notice("Board drawing dropped (\(reason, privacy: .public)); the board closed")
        }
    }
}
