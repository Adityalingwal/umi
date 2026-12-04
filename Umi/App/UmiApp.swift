import AppKit

@main
enum UmiApp {
    static func main() {
        ScreenAccessProbe.exitIfRequested(arguments: CommandLine.arguments)
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyListener: KeyListener?
    private var brain: ChosenBrain?
    private var notchPanel: NotchPanel?
    private var chatWindow: ChatWindowKeeper?
    private var conversation: Conversation?
    private var jobs: Jobs?
    private let memory = MemoryStore(defaults: .standard)
    private lazy var offers = MemoryOffers(memory: memory)
    private let modelBuilds = ModelBuilds()
    private var turns: Task<Void, Never>?
    private var holdTagging: Task<Void, Never>?
    private var microphoneLines: Task<Void, Never>?
    private let turnParts = TurnParts()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.isTestHost(ProcessInfo.processInfo.environment) else { return }
        let accessibility = AccessibilityPermission(defaults: .standard)
        let keys = ChosenKeys(defaults: .standard)
        let keyListener = KeyListener(accessibility: accessibility, keys: keys)
        let parts = BrainParts(environment: ProcessInfo.processInfo.environment, defaults: .standard)
        let brain = parts.makeChosenBrain(defaults: .standard)
        brain.prepare()
        self.brain = brain
        let check = parts.makeCheck()
        let settings = makeSettings(brain: brain, check: check, accessibility: accessibility, keys: keys)
        keyListener.start()
        self.keyListener = keyListener
        let conversation = Conversation(
            store: ChatStore(folder: Self.chatFolder(defaults: .standard)),
            newChatAfter: ChatGap.length(defaults: .standard)
        )
        self.conversation = conversation
        let jobs = Self.makeJobs(parts, memory: memory)
        self.jobs = jobs
        let notch = Notch(pasteboard: .general, workspace: .shared, defaults: .standard)
        showHome(
            notch: notch,
            conversation: conversation,
            jobs: jobs,
            settings: settings,
            typingPresses: keyListener.typingPresses
        )
        #if DEBUG
        if let holdFile = HoldFile.atLaunch(defaults: .standard) {
            let picks = BrainPicks.atLaunch(defaults: .standard, brain: brain)
            let holds = picks?.applied(to: holdFile.holds) ?? holdFile.holds
            startTurns(
                questions: QuestionSources(audio: holdFile, holds: holds, notch: notch),
                escapes: keyListener.escapes,
                chatChanges: (settings.chatClears, notch.chatDeletions),
                brain: BrainWithJobs(brain: brain, jobs: jobs),
                conversation: conversation
            )
            return
        }
        #endif
        startTurns(
            questions: QuestionSources(
                audio: Self.audioSource(microphone: settings.microphone), holds: keyListener.holds, notch: notch
            ),
            escapes: keyListener.escapes,
            chatChanges: (settings.chatClears, notch.chatDeletions),
            brain: BrainWithJobs(brain: brain, jobs: jobs),
            conversation: conversation
        )
    }

    private static func chatFolder(defaults: UserDefaults) -> URL {
        #if DEBUG
        if let folder = defaults.string(forKey: "UmiChatFolder") {
            return URL(filePath: folder)
        }
        #endif
        return umiFolder
    }

    private static func jobsFolder(defaults: UserDefaults) -> URL {
        #if DEBUG
        if let folder = defaults.string(forKey: "UmiJobsFolder") {
            return URL(filePath: folder)
        }
        #endif
        return umiFolder.appending(path: "Jobs")
    }

    private static var umiFolder: URL {
        URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "Umi")
    }

    private func showHome(
        notch: Notch,
        conversation: Conversation,
        jobs: Jobs,
        settings: UmiSettings,
        typingPresses: AsyncStream<Void>
    ) {
        let chatWindow = ChatWindowKeeper(
            notch: notch,
            conversation: conversation,
            jobs: jobs,
            builds: modelBuilds,
            settings: settings,
            defaults: .standard
        )
        let notchPanel = NotchPanel(
            notch: notch,
            conversation: conversation,
            jobs: jobs,
            builds: modelBuilds,
            chatWindow: chatWindow,
            settings: settings,
            offers: offers
        )
        notchPanel.show(notificationCenter: .default, typingPresses: typingPresses)
        chatWindow.reopenIfItWasOpen()
        self.notchPanel = notchPanel
        self.chatWindow = chatWindow
        followMicrophoneLines(of: settings.microphone)
    }

    // The shared scheme's Test action sets this variable in the app that hosts the tests.
    private static func isTestHost(_ environment: [String: String]) -> Bool {
        environment["UMI_TEST_HOST"] == "1"
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        chatWindow?.open()
        return false
    }

    // The answer stops as Quit begins, so no request runs on while the saves are awaited; the text shown so far
    // is the answer that is saved. The turn stops first, so a second ask with the front window's document never starts.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        turnParts.stop()
        modelBuilds.stopAtQuit()
        brain?.stop()
        jobs?.quitBegins()
        guard let conversation else { return .terminateNow }
        let jobs = jobs
        let memory = memory
        Task {
            await conversation.saveAnswerBeforeQuit()
            await jobs?.saved()
            await memory.saved()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        turns?.cancel()
        holdTagging?.cancel()
        microphoneLines?.cancel()
        jobs?.stopAtQuit()
        keyListener?.stop()
        notchPanel?.stop()
    }

    private func startTurns(
        questions: QuestionSources,
        escapes: AsyncStream<Void>,
        chatChanges: (clears: AsyncStream<Void>, deletions: AsyncStream<UUID>),
        brain: BrainWithJobs,
        conversation: Conversation
    ) {
        let cursor = UmiCursor()
        let cursorPanel = CursorPanel(cursor: cursor)
        let pointer = Self.makePointer()
        let screen = ScreenCapture.atLaunch(defaults: .standard, bundle: .main)
        let board = Self.makeBoard(conversation: conversation)
        let bundleURL = Bundle.main.bundleURL
        let parts = turnParts
        let background = ChatBackgroundWork(builds: modelBuilds, jobs: brain.jobs)
        let (holds, tagging) = ChatHold.tagging(questions.holds, by: conversation)
        holdTagging = tagging
        turns = Task { [notchPanel = self.notchPanel, memory = self.memory, offers = self.offers] in
            await Self.loadSaved(conversation: conversation, jobs: brain.jobs, memory: memory)
            let speaker = await Speaker.atLaunch(bundleURL: bundleURL, defaults: .standard, session: .shared)
            let turn = Turn(
                audioSource: questions.audio,
                speech: await SpeechToText.atLaunch(bundleURL: bundleURL, defaults: .standard, session: .shared),
                speaker: speaker,
                screen: screen,
                brain: brain,
                builds: background.builds,
                conversation: conversation,
                memory: memory,
                offers: offers,
                cursor: cursor,
                cursorPanel: cursorPanel,
                pointer: pointer,
                board: board,
                parts: parts
            )
            await withDiscardingTaskGroup { group in
                group.addTask {
                    await Self.followQuestions(holds, questions, turn: turn)
                }
                group.addTask {
                    for await _ in escapes {
                        await Self.escape(turn: turn, notchPanel: notchPanel)
                    }
                }
                group.addTask {
                    await ChatChanges.follow(chatChanges, of: conversation, turn: turn, board: board, with: background)
                }
                group.addTask {
                    await turn.followModelEndings()
                }
                group.addTask {
                    await JobEndings.follow(brain.jobs, into: conversation, notchPanel: notchPanel,
                                           speech: JobEndSpeech(speaker: speaker, parts: parts, board: board))
                }
            }
        }
    }

    // Held keys, typed questions and clicks on a drawing, each in its own loop so one never waits for another.
    private static func followQuestions(_ holds: AsyncStream<ChatHold>, _ sources: QuestionSources, turn: Turn) async {
        await withDiscardingTaskGroup { group in
            group.addTask {
                for await hold in holds {
                    await turn.handle(hold.event, inChat: hold.chatID, at: hold.time)
                }
            }
            group.addTask {
                for await question in sources.typed {
                    await turn.ask(typed: question.text, readsAloud: question.readsAloud, inChat: question.chatID)
                }
            }
            group.addTask {
                for await replay in sources.replays {
                    await turn.replay(drawing: replay.drawingID, inChat: replay.chatID, readsAloud: replay.readsAloud)
                }
            }
        }
    }

    private static func escape(turn: Turn, notchPanel: NotchPanel?) {
        let wasAnswering = turn.isAnswering
        turn.escape()
        guard !wasAnswering else { return }
        notchPanel?.escape()
    }

    private static func makeBoard(conversation: Conversation) -> Board {
        let content = BoardContent()
        return Board(
            content: content,
            window: BoardWindow(content: content),
            isCurrentChat: { [weak conversation] chatID in conversation?.currentChatID == chatID },
            keep: { [weak conversation] drawing, id, chatID in
                conversation?.keepDrawing(
                    Data(drawing.document.utf8), as: ChatDrawing(id: id, title: drawing.title), underAnswerIn: chatID
                )
            }
        )
    }
}

// In its own extension, so the class's body stays within SwiftLint's length limit.
extension AppDelegate {
    // Read before any question is taken, so no question, answer or job can replace what was saved first.
    fileprivate static func loadSaved(conversation: Conversation, jobs: Jobs, memory: MemoryStore) async {
        await jobs.load()
        await conversation.load()
        await memory.load(from: conversation.memoryDatabase)
        jobs.followInternet(InternetUpdates.atLaunch(defaults: .standard))
    }

    fileprivate static func makeJobs(_ parts: BrainParts, memory: MemoryStore) -> Jobs {
        parts.makeJobs(
            folder: jobsFolder(defaults: .standard), workspace: .shared, memory: memory, defaults: .standard
        )
    }

    fileprivate func makeSettings(
        brain: ChosenBrain,
        check: BrainCheck,
        accessibility: AccessibilityPermission,
        keys: ChosenKeys
    ) -> UmiSettings {
        UmiSettings(
            permissions: PermissionRows(
                microphone: MicrophonePermission(),
                screen: .atLaunch(defaults: .standard),
                accessibility: accessibility,
                relauncher: AppRelauncher()
            ),
            brains: BrainOptions(brain: brain, check: check),
            keys: keys,
            microphone: ChosenMicrophone(defaults: .standard, source: MicrophoneDevices()),
            memory: memory,
            bundle: .main
        )
    }

    fileprivate static func audioSource(
        defaults: UserDefaults = .standard,
        microphone: ChosenMicrophone
    ) -> any AudioSource {
        #if DEBUG
        if let path = defaults.string(forKey: "UmiMicrophoneFile") {
            return MicrophoneFileSource(choice: microphone, file: AudioFileSource(fileURL: URL(filePath: path)))
        }
        #endif
        return MicrophoneSource(permission: MicrophonePermission(), choice: microphone)
    }

    fileprivate func followMicrophoneLines(of microphone: ChosenMicrophone) {
        microphoneLines = Task { [weak self] in
            for await line in microphone.fallbackLines {
                self?.notchPanel?.show(line: line)
            }
        }
    }

    fileprivate static func makePointer() -> Pointer {
        let overlay = PointerOverlay()
        let trail = Trail()
        return Pointer(
            overlay: overlay,
            panel: PointerPanel(overlay: overlay),
            trail: trail,
            trailPanel: PointerPanel(trail: trail),
            workspace: .shared
        )
    }
}
