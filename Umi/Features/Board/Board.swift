import Foundation
import OSLog

// Each chat keeps its own drawings; only that chat's questions are told about them or change them. A drawing that was
// drawn is kept in its chat through `keep`, as far as it got.
final class Board {
    private let content: BoardContent
    private let window: BoardWindow
    // A drawing of an answer still running in a chat that was left goes on for that chat, out of sight.
    private let isCurrentChat: (UUID) -> Bool
    // Called with a drawing that was drawn, the id it is kept under and its chat.
    private let keep: (Drawing, UUID, UUID) -> Void
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Board")
    private var drawings: [UUID: ChatDrawings] = [:]
    private var draft: DrawingDraft?
    // The chat whose drawing the board holds, or draws now.
    private var chatID: UUID?
    // The kept 3D model the board shows or last showed, and the chat that keeps it.
    private(set) var shownModel: ShownModel?

    private var held: ChatDrawings.Held? {
        get { chatID.flatMap { drawings[$0]?.held } }
        set {
            guard let chatID else { return }
            drawings[chatID, default: ChatDrawings()].held = newValue
        }
    }

    init(
        content: BoardContent,
        window: BoardWindow,
        isCurrentChat: @escaping (UUID) -> Bool,
        keep: @escaping (Drawing, UUID, UUID) -> Void = { _, _, _ in }
    ) {
        self.content = content
        self.window = window
        self.isCurrentChat = isCurrentChat
        self.keep = keep
    }

    var isDrawing: Bool { draft != nil }

    // The board shows a chat's drawing only while it holds that chat's.
    func brief(forChat chatID: UUID) -> String? {
        let drawings = drawings[chatID]
        return BoardBrief.text(
            held: drawings?.held, saved: drawings?.saved ?? [], isShown: window.isShown && self.chatID == chatID
        )
    }

    // The chat's kept drawings as its folder holds them, oldest first, read again for the next question.
    func know(_ files: [KeptDrawingFile], forChat chatID: UUID) {
        let known = drawings[chatID]?.saved ?? []
        let saved = files.compactMap { file in
            known.first { $0.id == file.id } ?? SavedDrawing(id: file.id, title: file.title, svg: file.svg)
        }
        if saved.count < files.count {
            logger.error("Kept drawings that could not be read again: \(files.count - saved.count, privacy: .public)")
        }
        drawings[chatID, default: ChatDrawings()].saved = saved
    }

    func expectDrawing(forChat chatID: UUID) {
        claim(for: chatID)
        guard draft == nil, held == nil else { return }
        open(nil, forChat: chatID)
    }

    func open(_ title: String?, forChat chatID: UUID) {
        claim(for: chatID)
        if var draft, let title, !draft.isEdit, draft.steps.isEmpty, draft.replaying == nil {
            draft.title = title
            self.draft = draft
            window.setTitle(title)
            return
        }
        let draft = DrawingDraft(title: title)
        self.draft = draft
        content.startDrawing()
        window.setTitle(draft.title)
        show(forChat: chatID)
        logger.notice("Board opened for a new drawing, Drawing… shows")
    }

    // The drawing named, else the one on the board, else the newest kept one is what the edit changes.
    func edit(_ title: String, of baseTitle: String?, forChat chatID: UUID) throws {
        guard let base = drawings[chatID]?.base(named: baseTitle) else { throw DrawingError.noDiagram }
        claim(for: chatID)
        held = base
        draft = DrawingDraft(title: title, isEdit: true)
        content.startEditing(base.drawing)
        window.setTitle(title)
        show(forChat: chatID)
        let (count, source) = (base.drawing.steps.count, base.isStopped ? "a stopped drawing" : "a drawing")
        logger.notice("Board edits \(source, privacy: .public): \(count, privacy: .public) steps on the board")
    }

    // The newest kept drawing with that title is drawn again, step by step.
    func reopen(_ title: String, forChat chatID: UUID) throws -> SavedDrawing {
        let state = drawings[chatID]
        // With no chats database nothing is kept, but the drawing on the board can still be shown again.
        let onBoard = state?.held.map { SavedDrawing(id: $0.id, drawing: $0.drawing) }
            .flatMap { $0.isNamed(title) ? $0 : nil }
        guard let saved = state?.saved(named: title) ?? onBoard else { throw DrawingError.noDiagram }
        replay(saved, forChat: chatID)
        return saved
    }

    // The steps come with `add`, each as its sentence is spoken, as the first time; nothing is kept again.
    func replay(_ saved: SavedDrawing, forChat chatID: UUID) {
        claim(for: chatID)
        if drawings[chatID]?.saved.contains(where: { $0.id == saved.id }) != true {
            drawings[chatID, default: ChatDrawings()].saved.append(saved)
        }
        draft = DrawingDraft(title: saved.drawing.title, replaying: saved)
        content.startDrawing()
        window.setTitle(saved.drawing.title)
        show(forChat: chatID)
        let count = saved.drawing.steps.count
        logger.notice("Board shows a kept drawing again, step by step: \(count, privacy: .public) steps")
    }

    func add(_ step: DrawingStep, piece: Int) {
        guard draft != nil else { return }
        draft?.add(step, piece: piece)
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
        if draft.isModel {
            if !reveal.isEmpty {
                content.model?.show(upTo: draft.revealedSteps)
                content.modelShowing()
                logger.notice("Board asked the model page for step \(draft.revealedSteps, privacy: .public)")
            }
        } else if !reveal.isEmpty {
            content.reveal(reveal, replacing: draft.isEdit && reveal.isFirst && !reveal.steps.isEmpty)
            logger.notice(
                """
                Board showed up to step \(draft.revealedSteps, privacy: .public): \
                \(reveal.steps.count, privacy: .public) steps and \(reveal.definitions.count, privacy: .public) \
                definitions added
                """
            )
        }
        if let failsAt = draft.failsAtPiece, count > failsAt {
            end(because: "its failure line started playing")
        }
    }

    func fail(atPiece piece: Int) {
        guard draft != nil else { return }
        draft?.fail(atPiece: piece)
        logger.notice("Board drawing failed; it goes when the failure line starts playing")
    }

    func answerEnded() {
        end(because: "the answer ended before it was complete")
    }

    // Clear chat: the brain no longer knows any chat, so a drawing on screen goes too.
    func forget() {
        draft = nil
        shownModel = nil
        drawings = [:]
        chatID = nil
        content.clear()
        window.hide()
        logger.notice("Board forgets every chat's drawings: the chats were cleared")
    }

    // A deleted chat's drawings go; the board closes when it held one of them.
    func forget(chat chatID: UUID) {
        drawings[chatID] = nil
        let showsDeleted = shownModel?.chatID == chatID
        shownModel = showsDeleted ? nil : shownModel
        guard self.chatID == chatID || showsDeleted else { return }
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
        shownModel = nil
    }

    private func end(because reason: String) {
        guard let draft else { return }
        self.draft = nil
        if draft.isModel {
            endModel(draft, because: reason)
            return
        }
        if let replayed = draft.replaying {
            endReplay(of: replayed, shown: draft.revealedSteps, because: reason)
            return
        }
        guard draft.isComplete else {
            endIncomplete(draft, because: reason)
            return
        }
        var finished = draft
        let late = finished.reveal(sentences: .max)
        if !late.definitions.isEmpty {
            content.reveal(late, replacing: false)
        }
        finish(finished.drawing, id: draft.id, isStopped: false)
        logger.notice("Board drawing complete with \(draft.steps.count, privacy: .public) steps")
    }

    // The steps already shown stay on the board and are kept, as far as they got, for a correction. With none shown,
    // nothing is kept and the board goes back to the drawing it held, or closes.
    private func endIncomplete(_ draft: DrawingDraft, because reason: String) {
        guard draft.revealedSteps > 0 else {
            restoreHeld(because: reason)
            return
        }
        finish(draft.shownDrawing, id: draft.id, isStopped: true)
        logger.notice(
            "Board keeps \(draft.revealedSteps, privacy: .public) shown steps (\(reason, privacy: .public))"
        )
    }

    private func finish(_ drawing: Drawing, id: UUID, isStopped: Bool) {
        held = ChatDrawings.Held(id: id, drawing: drawing, isStopped: isStopped)
        guard let chatID else { return }
        drawings[chatID, default: ChatDrawings()].keep(SavedDrawing(id: id, drawing: drawing))
        keep(drawing, id, chatID)
    }

    // A replay that was stopped shows the whole drawing again at once, and the drawing stays as it was kept.
    private func endReplay(of saved: SavedDrawing, shown: Int, because reason: String) {
        held = ChatDrawings.Held(id: saved.id, drawing: saved.drawing, isStopped: false)
        let total = saved.drawing.steps.count
        guard shown < total else {
            logger.notice("Board replay showed all \(total, privacy: .public) steps")
            return
        }
        content.show(saved.drawing)
        logger.notice(
            """
            Board replay ended early (\(reason, privacy: .public)) after \(shown, privacy: .public) of \
            \(total, privacy: .public) steps; the whole drawing shows
            """
        )
    }

    private func restoreHeld(because reason: String) {
        if let kept = held?.drawing {
            content.show(kept)
            window.setTitle(kept.title)
            logger.notice("Board drawing dropped (\(reason, privacy: .public)); the drawing kept before it is back")
        } else {
            content.clear()
            window.hide()
            logger.notice("Board drawing dropped (\(reason, privacy: .public)); the board closed")
        }
    }
}

// In its own extension, so the class's body stays within SwiftLint's length limit.
extension Board {
    // The model's page is put on the board and run in its closed box; its steps' sentences come back once it is up.
    // With a page that does not run, the board goes back to what it showed before, and nothing is kept.
    func openModel(_ title: String, page: String, forChat chatID: UUID) async throws -> [String] {
        claim(for: chatID)
        let scene = ModelScene()
        let draft = DrawingDraft(title: title, isModel: true)
        self.draft = draft
        content.startModel(scene)
        window.setTitle(title)
        show(forChat: chatID)
        logger.notice("Board opened for a new 3D model, Building… shows")
        do {
            let sentences = try await scene.load(page)
            content.modelLoaded(sentences: sentences)
            return sentences
        } catch {
            if self.draft?.id == draft.id {
                self.draft = nil
                restoreHeld(because: "its page did not run")
            }
            throw error
        }
    }

    // The model the board now plays is kept in `source`, which may not be the chat whose board it is on.
    func showing(_ model: ChatDrawing, keptIn source: UUID) {
        shownModel = ShownModel(chatID: source, model: model)
    }

    // The steps shown stay on the board, which then holds no drawing for a question to change; with none shown the
    // board goes back.
    private func endModel(_ draft: DrawingDraft, because reason: String) {
        guard draft.revealedSteps > 0 else {
            shownModel = nil
            restoreHeld(because: reason)
            return
        }
        held = nil
        let (shown, total) = (draft.revealedSteps, draft.steps.count)
        logger.notice(
            """
            Board model ended after \(shown, privacy: .public) of \(total, privacy: .public) steps \
            (\(reason, privacy: .public))
            """
        )
    }
}
