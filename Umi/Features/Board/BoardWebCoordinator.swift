import OSLog
import WebKit

@MainActor
final class BoardWebCoordinator: NSObject, WKNavigationDelegate {
    private struct Command {
        let pieces: [ShownPiece]
        let clears: Bool
    }

    private let webView: BoardWebPage
    private let commands: AsyncStream<Command>
    private let commandContinuation: AsyncStream<Command>.Continuation
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Board")
    private var sending: Task<Void, Never>?
    private var isLoaded = false
    private var shownID: UUID?
    private var shownCount = 0

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.isTextInteractionEnabled = false
        webView = BoardWebPage(frame: .zero, configuration: configuration)
        (commands, commandContinuation) = AsyncStream.makeStream(of: Command.self)
        super.init()
    }

    func start() -> WKWebView {
        webView.navigationDelegate = self
        webView.underPageBackgroundColor = BoardPaper.nsColor
        webView.loadHTMLString(BoardPage.html, baseURL: nil)
        return webView
    }

    func stop() {
        sending?.cancel()
        sending = nil
        commandContinuation.finish()
    }

    // The web view shows each piece once, in order; a different drawing clears the page with its first pieces.
    func show(_ drawing: ShownDrawing) {
        let isNew = drawing.id != shownID
        if isNew {
            shownID = drawing.id
            shownCount = 0
        }
        let pieces = Array(drawing.pieces.dropFirst(shownCount))
        shownCount = drawing.pieces.count
        guard isNew || !pieces.isEmpty else { return }
        commandContinuation.yield(Command(pieces: pieces, clears: isNew))
    }

    // Only the page Umi loaded is ever shown; a link, a form or a script asking for another page gets nothing.
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        isLoaded ? .cancel : .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        guard !isLoaded else { return }
        isLoaded = true
        sending = Task { [weak self, commands] in
            for await command in commands {
                guard let self else { return }
                await run(command)
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        let code = (error as NSError).code
        logger.error("The board page did not load: error \(code, privacy: .public)")
    }

    private func run(_ command: Command) async {
        let pieces = command.pieces.map { ["markup": $0.markup, "isStep": $0.say != nil, "fades": $0.fades] }
        let arguments: [String: Any] = ["pieces": pieces, "clears": command.clears]
        guard let added = await evaluate(BoardPage.show, arguments: arguments) else { return }
        if added < 0 {
            logger.error("A piece of the drawing could not be read as SVG by the board page")
        } else {
            let count = command.pieces.count
            logger.notice("The board page took \(count, privacy: .public) pieces, \(added, privacy: .public) groups")
        }
    }

    private func evaluate(_ script: String, arguments: [String: Any]) async -> Int? {
        do {
            return try await webView.callAsyncJavaScript(
                script, arguments: arguments, in: nil, contentWorld: .defaultClient
            ) as? Int
        } catch is CancellationError {
            return nil
        } catch {
            let code = (error as NSError).code
            logger.error("The board page could not be changed: error \(code, privacy: .public)")
            return nil
        }
    }
}
