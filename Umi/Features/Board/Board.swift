import Foundation
import OSLog

final class Board {
    private let content: BoardContent
    private let window: BoardWindow
    // A drawing of an answer still running in a chat that was left goes on for that chat, out of sight.
    private let isCurrentChat: (UUID) -> Bool
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Board")
    private var lastComplete: Drawing?
    private var unfinished: Drawing?
    private var draft: DrawingDraft?
    // The chat whose answers drew what the board holds: only that chat's questions are told about it or change it.
    private var chatID: UUID?

    init(content: BoardContent, window: BoardWindow, isCurrentChat: @escaping (UUID) -> Bool) {
        self.content = content
        self.window = window
        self.isCurrentChat = isCurrentChat
    }

    var isDrawing: Bool {
        draft != nil
    }

    func brief(forChat chatID: UUID) -> String? {
        guard self.chatID == chatID else { return nil }
        return BoardBrief.text(unfinished: unfinished, lastComplete: lastComplete, isShown: window.isShown)
    }

    func expectDrawing(forChat chatID: UUID) {
        claim(for: chatID)
        guard draft == nil, lastComplete == nil, unfinished == nil else { return }
        open(nil, forChat: chatID)
    }

    func open(_ title: String?, forChat chatID: UUID) {
        claim(for: chatID)
        if var draft, let title, !draft.isEdit, draft.rows.isEmpty {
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
        guard self.chatID == chatID, let base = unfinished ?? lastComplete else { throw DrawingError.noDiagram }
        let source = unfinished == nil ? "the last complete drawing" : "the drawing that was stopped"
        draft = DrawingDraft(title: title, base: base)
        content.startEditing(base)
        window.setTitle(title)
        show(forChat: chatID)
        logger.notice("Board edits \(source, privacy: .public): \(base.marks.count, privacy: .public) marks stay")
    }

    func reopen(forChat chatID: UUID) throws {
        guard self.chatID == chatID, let lastComplete else { throw DrawingError.noDiagram }
        content.show(lastComplete)
        window.setTitle(lastComplete.title)
        show(forChat: chatID)
        let count = lastComplete.marks.count
        logger.notice("Board shows the last complete drawing again: \(count, privacy: .public) marks")
    }

    func add(_ marks: [BoardMark], removing removedIDs: [String]) throws {
        guard draft != nil else { return }
        guard let row = try draft?.add(marks, removing: removedIDs) else { return }
        let number = draft?.rows.count ?? 0
        let total = draft?.markCount ?? 0
        logger.notice(
            """
            Board placed row \(number, privacy: .public): \(row.added.count, privacy: .public) added, \
            \(row.removedIDs.count, privacy: .public) removed, \(total, privacy: .public) on the board
            """
        )
    }

    func endReading() {
        draft?.endReading()
    }

    func reveal(sentences count: Int) {
        guard var draft else { return }
        let rows = draft.reveal(sentences: count)
        self.draft = draft
        if !rows.isEmpty {
            content.reveal(rows)
            let added = rows.reduce(0) { $0 + $1.added.count }
            let removed = rows.reduce(0) { $0 + $1.removedIDs.count }
            let row = draft.revealedRows
            logger.notice(
                """
                Board drew up to row \(row, privacy: .public): \(added, privacy: .public) added, \
                \(removed, privacy: .public) removed
                """
            )
        }
        if let failsAt = draft.failsAtSentence, count > failsAt {
            abandon(because: "its failure line started playing")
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

    func answerRead() {
        guard draft?.isEdit != true, unfinished != nil else { return }
        unfinished = nil
        logger.notice("Board forgets the stopped drawing: this answer did not edit it")
    }

    // The brain no longer knows the chat, so a drawing on screen goes too.
    func forget() {
        draft = nil
        unfinished = nil
        lastComplete = nil
        chatID = nil
        content.clear()
        window.hide()
        logger.notice("Board forgets its drawings: the chat was cleared or left")
    }

    func stop() {
        guard let draft else { return }
        if !draft.isComplete, draft.revealedRows > 0 || !draft.isEdit && draft.isNamed {
            let stopped = draft.shownDrawing
            unfinished = stopped
            let count = stopped.marks.count
            logger.notice("Board keeps the stopped drawing for a correction: \(count, privacy: .public) marks")
        }
        end(because: "it was stopped")
    }

    // Another chat was opened while this chat's answer still draws: the drawing goes on, out of sight, and stays this
    // chat's until a drawing of another chat or the next opening of a chat with no answer running replaces it.
    func chatOpenedWhileAnswering() {
        if let chatID, draft != nil, isCurrentChat(chatID) {
            window.show()
            logger.notice("Board shown again: its drawing's chat was opened while it still draws")
            return
        }
        guard window.isShown else { return }
        window.hide()
        logger.notice("Board hidden: another chat was opened while an answer runs")
    }

    private func show(forChat chatID: UUID) {
        guard isCurrentChat(chatID) else {
            logger.notice("Board kept hidden: its drawing's chat is not the open chat")
            return
        }
        window.show()
    }

    // A drawing of another chat is never kept beside this chat's: only one answer runs at a time, so none is drawing.
    private func claim(for chatID: UUID) {
        guard self.chatID != chatID else { return }
        unfinished = nil
        lastComplete = nil
        self.chatID = chatID
    }

    private func end(because reason: String) {
        guard let draft else { return }
        guard draft.isComplete else {
            abandon(because: reason)
            return
        }
        lastComplete = draft.drawing
        unfinished = nil
        self.draft = nil
        logger.notice("Board drawing complete with \(draft.drawing.marks.count, privacy: .public) marks")
    }

    private func abandon(because reason: String) {
        draft = nil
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
