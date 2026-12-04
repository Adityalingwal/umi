import Foundation

struct JobLaunch {
    static let tools = ["WebSearch", "WebFetch", "Read", "Write", "Edit"]
    static let toolsWithoutPrompt = ["WebSearch", "WebFetch"]
    private static let effort = "high"
    private static let settings = #"{"autoMemoryEnabled":false}"#
    static let addedVariables = ["DISABLE_TELEMETRY": "1", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1"]
    private static let providerSwitches: Set = [
        "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "AWS_BEARER_TOKEN_BEDROCK"
    ]

    let executableURL: URL
    let workFolder: URL
    let arguments: [String]
    let environment: [String: String]
    // Whether it takes up a conversation the job kept, or starts the job's conversation under its own id.
    let isResuming: Bool

    // A wake resumes the kept file by its path, in the job's own work folder. It never gives the id again: from
    // another folder Claude would start an empty conversation under it without saying so.
    init(
        executableURL: URL,
        workFolder: URL,
        jobID: UUID,
        resuming conversation: URL? = nil,
        appEnvironment: [String: String],
        adding extraEnvironment: [String: String] = [:]
    ) {
        self.executableURL = executableURL
        self.workFolder = workFolder
        isResuming = conversation != nil
        arguments = Self.arguments(
            instructions: JobInstructions.text,
            conversation: conversation.map { ["--resume", $0.path] }
                ?? ["--session-id", JobConversation.sessionID(of: jobID)]
        )
        environment = Self.environment(from: appEnvironment).merging(extraEnvironment) { _, added in added }
    }

    // A job runs only on the user's Claude subscription, so no key, other server or other provider reaches it.
    static func environment(from appEnvironment: [String: String]) -> [String: String] {
        ClaudeSubscription.childEnvironment(from: appEnvironment)
            .filter { !isProviderOverride($0.key) }
            .merging(addedVariables) { _, added in added }
    }

    static func isProviderOverride(_ name: String) -> Bool {
        name.hasPrefix("ANTHROPIC_") || providerSwitches.contains(name)
    }

    // The instructions are Umi's own fixed text, so the log shows them as a placeholder.
    var loggedArguments: String {
        let conversation = isResuming ? ["--resume", "<kept conversation>"] : ["--session-id", "<job id>"]
        return Self.arguments(instructions: "<Umi's job instructions>", conversation: conversation)
            .map { $0.isEmpty ? "\"\"" : $0 }
            .joined(separator: " ")
    }

    private static func arguments(instructions: String, conversation: [String]) -> [String] {
        [
            "-p",
            "--input-format", "stream-json",
            "--output-format", "stream-json",
            "--verbose",
            "--include-partial-messages",
            "--model", ClaudeSubscription.model,
            "--effort", effort,
            "--system-prompt", instructions,
            "--tools", tools.joined(separator: ","),
            "--allowedTools", toolsWithoutPrompt.joined(separator: ","),
            "--permission-mode", "acceptEdits",
            "--permission-prompts", "none",
            "--restricted",
            "--disable-slash-commands",
            "--setting-sources", "",
            "--settings", settings,
            "--strict-mcp-config"
        ] + conversation
    }
}
