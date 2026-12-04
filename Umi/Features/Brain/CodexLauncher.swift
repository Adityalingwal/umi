import Foundation
import OSLog

// Starts the Codex app server with only the one model and only web search, ready for threads.
final class CodexLauncher {
    private let executable: CodexExecutable
    private let folders: CodexFolders
    private let environment: [String: String]
    private let model: String
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private var hasCatalog = false

    init(executable: CodexExecutable, folders: CodexFolders, environment: [String: String], model: String) {
        self.executable = executable
        self.folders = folders
        self.environment = environment
        self.model = model
    }

    func start() async throws -> (CodexConnection, CodexLoginStamp) {
        guard let executableURL = executable.locate(environment: environment) else {
            throw BrainError.notInstalled(.codex)
        }
        try await folders.prepare()
        guard let login = CodexLoginStamp(of: folders.userLogin) else {
            throw BrainError.notSignedIn(.codex)
        }
        if !hasCatalog {
            try await buildCatalog(executableURL: executableURL)
            hasCatalog = true
        }
        let connection = try launch(
            executableURL,
            arguments: CodexArguments.answering(model: model, catalogPath: folders.catalog.path)
        )
        do {
            try await CodexGate.greet(connection)
            try await CodexGate.checkSignIn(connection)
            try await CodexGate.checkOnlyModel(connection, model: model)
        } catch {
            connection.stop()
            throw error
        }
        logger.notice("Codex is ready with only \(self.model, privacy: .public) and only web search")
        return (connection, login)
    }

    private func buildCatalog(executableURL: URL) async throws {
        let bootstrap = try launch(executableURL, arguments: CodexArguments.bootstrap(model: model))
        defer { bootstrap.stop() }
        try await CodexGate.greet(bootstrap)
        try await CodexGate.checkSignIn(bootstrap)
        _ = try await bootstrap.request("model/list", ["includeHidden": true])
        do {
            try await CodexCatalog.write(model: model, from: folders.modelsCache, to: folders.catalog)
        } catch let error as BrainError {
            throw error
        } catch {
            logger.error("The Codex catalog could not be built: \(error.localizedDescription)")
            throw BrainError.codexCannotUseModel
        }
        logger.notice("Built the one-model Codex catalog")
    }

    private func launch(_ executableURL: URL, arguments: [String]) throws -> CodexConnection {
        let connection = CodexConnection(
            executableURL: executableURL,
            arguments: arguments,
            environment: CodexSubscription.childEnvironment(from: environment, home: folders.home),
            workingDirectory: folders.work
        )
        do {
            try connection.start()
        } catch {
            logger.error("Codex did not start: \(error.localizedDescription)")
            throw BrainError.didNotStart(.codex)
        }
        return connection
    }
}
