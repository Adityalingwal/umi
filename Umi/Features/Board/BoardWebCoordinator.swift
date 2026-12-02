import OSLog
import WebKit

@MainActor
final class BoardWebCoordinator: NSObject, WKNavigationDelegate {
    private enum Command {
        case clear
        case append(ShownPiece)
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

    // The web view shows each piece once, in order; a different drawing starts the page again.
    func show(_ drawing: ShownDrawing) {
        if drawing.id != shownID {
            shownID = drawing.id
            shownCount = 0
            commandContinuation.yield(.clear)
        }
        for piece in drawing.pieces.dropFirst(shownCount) {
            commandContinuation.yield(.append(piece))
        }
        shownCount = drawing.pieces.count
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
        logger.error("The board page did not load: \(error.localizedDescription, privacy: .public)")
    }

    private func run(_ command: Command) async {
        switch command {
        case .clear:
            _ = await evaluate(BoardPage.clear, arguments: [:])
        case .append(let piece):
            let arguments: [String: Any] = ["markup": piece.markup, "fades": piece.fades, "isStep": piece.say != nil]
            let added = await evaluate(BoardPage.append, arguments: arguments)
            logger.notice("The board page took a piece: \(String(describing: added), privacy: .public) groups")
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
            logger.error("The board page could not be changed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
