import Foundation

// What a question is given from the chat it was asked in, and from no other chat: that chat's earlier exchanges, the
// files its follow-ups are asked with, the jobs started from it, its board drawing and the note it started
// from. The two exceptions: a chat the 30-minute rule started is also given the last exchanges of the chat it started
// after (saved with it), and the note a chat started from and the files it took along come from the chat where it
// was asked for.
struct QuestionContext {
    let earlierExchanges: [Exchange]
    let previousChatExchanges: [Exchange]
    let note: String?
    let files: [GivenFiles.Given]
    // Where the files sit in the API request: in the user turn of this exchange of the window, or nil for the question.
    let filesExchange: Int?
    // Where the window of exchanges starts in the chat's whole sequence, for the brain that keeps a conversation.
    let windowStart: Int
    // Files of the chat's earlier question that cannot be read now (moved, deleted, grown too large); Umi says so in
    // one line, once per file in a run.
    let filesNotRead: [GivenFiles.CannotRead]
    // The jobs of the question's chat that may be told, newest first.
    let jobs: [Job]
    let boardBrief: String?
    // The 3D models still being built in the question's chat, and those it has kept.
    let buildingModels: [ModelBuild]
    let keptModels: [ChatDrawing]
    // The model on the board that another chat keeps.
    let boardModel: ChatDrawing?

    // The jobs are those that may be told to a question, newest first. A follow-up's files are read again first,
    // once the picture a question kept is written.
    init(for question: QuestionPlace, conversation: Conversation, files: GivenFiles, jobs: [Job], board: Board,
         builds: [ModelBuild] = []) async {
        let own = files.ownFiles(of: question)
        if own == nil {
            await conversation.saved()
        }
        let (window, followUpFiles) = conversation.window(for: question)
        var given = own
        var notRead: [GivenFiles.CannotRead] = []
        if given == nil {
            let again = await files.readAgain(followUpFiles, inChat: question.chatID)
            given = again?.given
            notRead = again?.cannotRead ?? []
        }
        self.files = given ?? []
        filesExchange = own == nil ? window.filesExchange : nil
        windowStart = window.start
        filesNotRead = notRead
        earlierExchanges = window.own
        previousChatExchanges = window.carried
        note = conversation.note(ofChat: question.chatID)
        self.jobs = jobs.filter { $0.chatID == question.chatID }
        buildingModels = builds
        keptModels = conversation.models(inChat: question.chatID)
        boardModel = KeptModels.shown(on: board, notIn: question.chatID, conversation: conversation)?.model
        await Self.teachBoard(board, of: question.chatID, from: conversation)
        boardBrief = board.brief(forChat: question.chatID)
    }

    // The board is told the chat's kept drawings as their files hold them now, after the saves asked for before.
    private static func teachBoard(_ board: Board, of chatID: UUID, from conversation: Conversation) async {
        var files: [KeptDrawingFile] = []
        for drawing in conversation.drawings(inChat: chatID) where !drawing.isModel {
            guard let svg = await conversation.drawingFile(drawing.id, inChat: chatID) else { continue }
            files.append(KeptDrawingFile(id: drawing.id, title: drawing.title, svg: svg))
        }
        board.know(files, forChat: chatID)
    }

    var jobBrief: String? {
        JobBrief.text(for: jobs)
    }

    var modelBrief: String? {
        ModelBrief.text(
            forBuilding: buildingModels.map(\.title), kept: keptModels.map(\.title), onBoard: boardModel?.title
        )
    }
}
