import AppKit
import OSLog

// A job reads the web and could be led to write a script, so only a document is opened; anything else is only shown.
struct JobFileOpener {
    private static let finderID = "com.apple.finder"

    private let workspace: NSWorkspace
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")

    init(workspace: NSWorkspace) {
        self.workspace = workspace
    }

    // Umi is not the active app, so the system leaves Finder behind unless Finder itself is opened.
    private func bringFinderForward() async {
        guard let finder = workspace.urlForApplication(withBundleIdentifier: Self.finderID) else { return }
        do {
            try await workspace.openApplication(at: finder, configuration: NSWorkspace.OpenConfiguration())
        } catch {
            logger.error("Finder could not be brought forward: \((error as NSError).code, privacy: .public)")
        }
    }

    // A name from the saved chat is only ever a file directly in the job's work folder. False when it is no longer
    // there, so nothing is opened or shown in its place.
    func open(fileNamed name: String, in workFolder: URL) async -> Bool {
        guard let place = await Self.place(ofFileNamed: name, in: workFolder) else {
            logger.notice("A job's file cannot be found in its folder")
            return false
        }
        await open(place)
        return true
    }

    // Nil when the file is no longer in the job's folder.
    func kind(ofFileNamed name: String, in workFolder: URL) async -> JobFile.Kind? {
        guard let place = await Self.place(ofFileNamed: name, in: workFolder) else { return nil }
        return await JobFile.checkedKind(of: place)
    }

    private static func place(ofFileNamed name: String, in workFolder: URL) async -> URL? {
        guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { return nil }
        let place = workFolder.appending(path: name)
        return await JobFile.exists(at: place) ? place : nil
    }

    private func open(_ url: URL) async {
        switch await JobFile.checkedKind(of: url) {
        case .document:
            do {
                try await workspace.open(url, configuration: NSWorkspace.OpenConfiguration())
                logger.notice("A job's file is a document: it was opened in the app the Mac uses for it")
            } catch {
                logger.error("A job's file could not be opened: \((error as NSError).code, privacy: .public)")
            }
        case .other:
            workspace.activateFileViewerSelecting([url])
            await bringFinderForward()
            logger.notice("A job's file is not a document: it was only shown in Finder")
        }
    }
}
