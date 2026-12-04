import AppKit

struct BrainParts {
    private let environment: [String: String]
    private let claudeExecutable: ClaudeExecutable
    private let codexExecutable: CodexExecutable
    private let codexFolders: CodexFolders
    private let claudeAPI: ClaudeAPI?

    init(environment: [String: String], defaults: UserDefaults) {
        self.environment = environment
        claudeAPI = Self.claudeAPI(defaults: defaults)
        let onlyFolder = Self.executablesFolder(defaults: defaults)
        claudeExecutable = ClaudeExecutable(fileManager: .default, onlyFolder: onlyFolder)
        codexExecutable = CodexExecutable(fileManager: .default, onlyFolder: onlyFolder)
        codexFolders = CodexFolders(bundleID: Bundle.main.bundleIdentifier ?? "Umi", environment: environment)
    }

    func makeChosenBrain(defaults: UserDefaults) -> ChosenBrain {
        ChosenBrain(
            claude: ClaudeBrain(
                subscription: ClaudeSubscription(executable: claudeExecutable, environment: environment),
                api: claudeAPI
            ),
            codex: CodexSubscription(executable: codexExecutable, folders: codexFolders, environment: environment),
            defaults: defaults
        )
    }

    func makeCheck() -> BrainCheck {
        BrainCheck(
            claudeExecutable: claudeExecutable,
            codexExecutable: codexExecutable,
            codexFolders: codexFolders,
            environment: environment
        )
    }

    func makeJobs(folder: URL, workspace: NSWorkspace, memory: MemoryStore, defaults: UserDefaults) -> Jobs {
        Jobs(
            runner: ClaudeJobRunner(
                executable: claudeExecutable,
                environment: environment,
                jobsFolder: folder,
                claudeFolder: FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude"),
                launchEnvironment: Self.jobProxy(defaults: defaults)
            ),
            opener: JobFileOpener(workspace: workspace),
            records: JobRecords(folder: folder),
            memory: memory,
            silenceLimit: Self.silenceLimit(defaults: defaults)
        )
    }

    // A proof cuts the job's internet alone: the proxy is in the job's environment only, never in Umi's or the
    // brain's.
    private static func jobProxy(defaults: UserDefaults) -> [String: String] {
        #if DEBUG
        if let proxy = defaults.string(forKey: "UmiJobProxy") {
            return ["HTTPS_PROXY": proxy, "HTTP_PROXY": proxy, "https_proxy": proxy, "http_proxy": proxy]
        }
        #endif
        return [:]
    }

    private static func silenceLimit(defaults: UserDefaults) -> Duration {
        #if DEBUG
        let seconds = defaults.integer(forKey: "UmiJobSilenceSeconds")
        if seconds > 0 {
            return .seconds(seconds)
        }
        #endif
        return JobSilenceWatch.defaultLimit
    }

    // An ephemeral session keeps no cache and no cookies on disk.
    private static func claudeAPI(defaults: UserDefaults) -> ClaudeAPI? {
        #if DEBUG
        guard !defaults.bool(forKey: "UmiNoClaudeKey") else { return nil }
        let failsOnPurpose = defaults.bool(forKey: "UmiFailClaudeAPI")
        #else
        let failsOnPurpose = false
        #endif
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        return ClaudeAPI(
            bundleURL: Bundle.main.bundleURL,
            session: URLSession(configuration: configuration),
            failsOnPurpose: failsOnPurpose
        )
    }

    private static func executablesFolder(defaults: UserDefaults) -> URL? {
        #if DEBUG
        defaults.string(forKey: "UmiBrainExecutables").map { URL(filePath: $0) }
        #else
        nil
        #endif
    }
}
