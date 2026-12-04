import AppKit
import Observation
import OSLog

@Observable
final class Notch {
    private static let readAloudKey = "readAloud"

    private(set) var isOpen = false
    private(set) var isHeld = false
    private(set) var readsAloud: Bool
    private(set) var panelContent = PanelPage.chat
    private(set) var banner: Job?
    private(set) var endedWord: NotchWord?
    private(set) var windowContent = HomeContent.chat
    private(set) var isWindowOpen = false
    // The chat whose Delete asks first; the alert shows while there is one.
    private(set) var chatToDelete: ChatSummary?
    // A search result's message, which the window's chat brings into view once that chat is current.
    private(set) var messageToShow: MessageToShow?
    private var windowPageBeforeSettings = HomeContent.chat
    private var isPanelFieldWanted = false
    private var isWindowFieldWanted = false
    @ObservationIgnored let questions: AsyncStream<SentQuestion>
    @ObservationIgnored private let questionContinuation: AsyncStream<SentQuestion>.Continuation
    @ObservationIgnored let drawingReplays = DrawingReplays()
    @ObservationIgnored let chatDeletions: AsyncStream<UUID>
    @ObservationIgnored private let chatDeletionContinuation: AsyncStream<UUID>.Continuation
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private let workspace: NSWorkspace
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Home")

    init(pasteboard: NSPasteboard, workspace: NSWorkspace, defaults: UserDefaults) {
        self.pasteboard = pasteboard
        self.workspace = workspace
        self.defaults = defaults
        readsAloud = defaults.object(forKey: Self.readAloudKey) as? Bool ?? true
        (questions, questionContinuation) = AsyncStream.makeStream(of: SentQuestion.self)
        (chatDeletions, chatDeletionContinuation) = AsyncStream.makeStream(of: UUID.self)
    }

    // The field's text is the current chat's half-typed text.
    func canSend(in conversation: Conversation) -> Bool {
        !question(in: conversation).isEmpty
    }

    func isFieldWanted(in place: AskPlace) -> Bool {
        switch place {
        case .panel: isPanelFieldWanted
        case .window: isWindowFieldWanted
        }
    }

    private func question(in conversation: Conversation) -> String {
        conversation.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func pointerEntered() {
        open()
    }

    // With the panel open the card already shows the end, so there is no banner and no word to keep.
    func jobEnded(_ job: Job) {
        guard !isOpen else { return }
        banner = job
        if case .failed = job.state {
            endedWord = .didNotFinish
        } else {
            endedWord = .done
        }
    }

    func jobStarted() {
        banner = nil
        endedWord = nil
    }

    func doneFaded() { endedWord = nil }

    func bannerFolded() {
        banner = nil
    }

    // The report is read, not hovered past, so it stays until a click outside or Esc.
    func showReport(of jobID: UUID) {
        open()
        isHeld = true
        panelContent = .report(jobID)
        logger.notice("The panel shows the job's report")
    }

    // Held at once, so the panel stays while the pointer is elsewhere.
    func typingKeyPressedTwice() {
        guard !(isOpen && isHeld) else {
            close()
            return
        }
        open()
        isHeld = true
        panelContent = .chat
        isPanelFieldWanted = true
    }

    func fieldTookFocus(in place: AskPlace) {
        switch place {
        case .panel: isPanelFieldWanted = false
        case .window: isWindowFieldWanted = false
        }
    }

    func windowOpened() {
        isWindowOpen = true
        isWindowFieldWanted = windowContent == .chat
    }

    func windowClosed() {
        isWindowOpen = false
        windowContent = .chat
    }

    // One button in one place opens and leaves Settings, so it stays under the pointer as the panel changes width.
    func toggleSettingsInPanel() {
        panelContent = panelContent == .chat ? .settings : .chat
        logger.notice("The panel shows \(self.panelContent == .chat ? "the chat" : "Settings", privacy: .public)")
    }

    func showSettingsInWindow() {
        windowPageBeforeSettings = windowContent
        windowContent = .settings
        logger.notice("The chat window shows Settings")
    }

    // Back from Settings goes to the page it was opened from.
    func leaveSettingsInWindow() {
        windowContent = windowPageBeforeSettings
        logger.notice("The chat window left Settings")
    }

    func showChatInWindow() {
        windowContent = .chat
        logger.notice("The chat window shows the chat")
    }

    // The chat becomes current, so the notch shows it too, with its own half-typed text and waiting files. From a
    // search result, the window's chat then shows that message.
    func openChat(_ chatID: UUID, of conversation: Conversation, at messageID: UUID? = nil) async {
        windowContent = .chat
        messageToShow = messageID.map { MessageToShow(chatID: chatID, messageID: $0) }
        let from = messageID == nil ? "its list" : "a search result"
        logger.notice("The chat window shows a chat from \(from, privacy: .public)")
        await conversation.open(chatID)
    }

    func messageShown() {
        messageToShow = nil
    }

    // "+" and Command+N: the empty chat shows where it was asked for, with its field ready for typing.
    func startNewChat(in conversation: Conversation, from place: AskPlace) {
        messageToShow = nil
        conversation.startNewChat()
        switch place {
        case .panel:
            panelContent = .chat
            isPanelFieldWanted = isOpen
        case .window:
            windowContent = .chat
            isWindowFieldWanted = true
        }
    }

    func showJobInWindow(_ jobID: UUID) {
        windowContent = .job(jobID)
        logger.notice("The chat window shows a job's page")
    }

    // A click on the switch readies the field beside it for the keys typed next.
    func toggleReadAloud(in place: AskPlace) {
        readsAloud.toggle()
        switch place {
        case .panel: isPanelFieldWanted = isOpen
        case .window: isWindowFieldWanted = true
        }
        defaults.set(readsAloud, forKey: Self.readAloudKey)
        logger.notice("Read aloud is now \(self.readsAloud ? "on" : "off", privacy: .public)")
    }

    func pointerLeft() {
        close()
    }

    func clickedOutside() {
        close()
    }

    func displaysChanged() {
        close()
    }

    func escape() -> Bool {
        guard isOpen else { return false }
        close()
        return true
    }

    // The chat moves into the window, so the panel closes and the window shows the chat, whatever page it had.
    func chatMovedToWindow() {
        close()
        windowContent = .chat
        logger.notice("The panel's window button was clicked")
    }

    // Only the panel's own field holds the panel; the text itself is shared with the window.
    func fieldEdited(in place: AskPlace) {
        guard place == .panel else { return }
        hold()
    }

    // The question goes to the chat it is typed in.
    func send(from place: AskPlace, in conversation: Conversation) {
        let question = question(in: conversation)
        guard !question.isEmpty else { return }
        if place == .panel {
            hold()
        }
        conversation.draft = ""
        let chatID = conversation.currentChatID
        questionContinuation.yield(SentQuestion(text: question, readsAloud: readsAloud, chatID: chatID))
        logger.notice("A typed question was sent")
    }

    func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    // A drop holds the panel as typing does, so the file stays in view while the user asks.
    func dropFiles(_ urls: [URL], into conversation: Conversation, in place: AskPlace) -> Bool {
        let files = urls.filter(\.isFileURL).map { WaitingFile.Source.file(($0 as NSURL).filePathURL ?? $0) }
        guard !files.isEmpty else { return false }
        conversation.addWaitingFiles(files)
        if place == .panel {
            hold()
        }
        logger.notice("Files were dropped on the chat: \(files.count, privacy: .public)")
        return true
    }

    // Only the chat page takes a pasted file. A file copied in Finder also puts its icon on the clipboard,
    // so files come first; text is pasted as text.
    func pasteFiles(into conversation: Conversation, in place: AskPlace) -> Bool {
        let showsChat = switch place {
        case .panel: isOpen && panelContent == .chat
        case .window: windowContent == .chat
        }
        guard showsChat else { return false }
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        if let urls, !urls.isEmpty {
            conversation.addWaitingFiles(urls.map { .file($0) })
            logger.notice("Files were pasted into the chat: \(urls.count, privacy: .public)")
            return true
        }
        guard pasteboard.string(forType: .string) == nil,
              let picture = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) else { return false }
        conversation.addWaitingFiles([.pastedPicture(picture)])
        logger.notice("A picture was pasted into the chat; it waits in memory only")
        return true
    }

    func canFind(_ file: SentFile) -> Bool {
        guard let place = file.place else { return false }
        return FileManager.default.fileExists(atPath: place.path)
    }

    // A sent file opens from where it is, in the app the Mac uses for it; false when it is no longer there.
    func openFile(_ file: SentFile) -> Bool {
        guard let place = file.place, canFind(file) else {
            logger.notice("A sent file cannot be found where it was")
            return false
        }
        if workspace.open(place) {
            logger.notice("A sent file was opened in the app the Mac uses for it")
        } else {
            logger.error("A sent file could not be opened")
        }
        return true
    }

    // A source's page opens in the browser through the system, as a click on a link does.
    func openSource(_ source: AnswerSource) {
        if workspace.open(source.address) {
            logger.notice("A source page was handed to the system to open: \(source.address.absoluteString)")
        } else {
            logger.error("A source page could not be opened")
        }
    }

    // Opening the panel shows the job's end on its card, so the banner and the word go.
    private func open() {
        isOpen = true
        banner = nil
        endedWord = nil
    }

    private func hold() {
        guard isOpen, !isHeld else { return }
        isHeld = true
        logger.notice("The user typed in the panel: it stays open until a click outside or Esc")
    }

    private func close() {
        isOpen = false
        isHeld = false
        isPanelFieldWanted = false
        panelContent = .chat
    }
}

// In its own extension, so the class's body stays within SwiftLint's length limit.
extension Notch {
    // The chat the open window shows: none while it is closed or shows a job's page or Settings.
    func chatShownInWindow(of conversation: Conversation) -> UUID? {
        isWindowOpen && windowContent == .chat ? conversation.currentChatID : nil
    }

    var isAskingToDeleteChat: Bool {
        get { chatToDelete != nil }
        set {
            if !newValue {
                chatToDelete = nil
            }
        }
    }

    // A click on a suggestion asks it at once, in the chat it shows under, as a typed question; the half-typed text
    // stays. Suggestions already taken by an earlier click ask nothing, so a double click asks once.
    func askNextStep(_ question: String, in conversation: Conversation, from place: AskPlace) {
        guard conversation.takeNextStep(question) else { return }
        if place == .panel {
            hold()
        }
        let chatID = conversation.currentChatID
        questionContinuation.yield(SentQuestion(text: question, readsAloud: readsAloud, chatID: chatID))
        logger.notice("A next step was asked as a typed question")
    }

    func askToDelete(_ chat: ChatSummary) {
        chatToDelete = chat
        logger.notice("Delete asks first")
    }

    // The turn stops the chat's running answer before the chat goes.
    func delete(_ chat: ChatSummary) {
        chatToDelete = nil
        logger.notice("The chat's delete was confirmed")
        chatDeletionContinuation.yield(chat.id)
    }

    func cancelDelete() {
        chatToDelete = nil
        logger.notice("The chat's delete was cancelled")
    }
}
