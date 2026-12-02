import OSLog
import WebKit

// One 3D model's page, running in the board's closed box. Umi loads it, reads its steps' sentences, and shows each
// step by calling the page's own umiShowStep as the voice reaches that step's sentence.
final class ModelScene: NSObject, WKNavigationDelegate, WKUIDelegate {
    private static let mostSteps = 12
    private static let longestSay = 300
    private static let loadLimit = Duration.seconds(15)

    let webView: ModelWebPage
    private let handler = ModelSchemeHandler()
    private let bundle: Bundle
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Board")
    private let targets: AsyncStream<Int>
    private let targetContinuation: AsyncStream<Int>.Continuation
    private var loading: CheckedContinuation<Void, any Error>?
    private var hasNavigated = false
    private var stepCount = 0
    private var shownSteps = 0
    private var driving: Task<Void, Never>?
    private var isStopped = false

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        webView = ModelWebPage(frame: .zero, configuration: ModelBox.configuration(handler: handler))
        (targets, targetContinuation) = AsyncStream.makeStream(of: Int.self)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.underPageBackgroundColor = BoardPaper.modelNSColor
        webView.alphaValue = 0
    }

    // Loads the page and runs it until its first frames, and gives back the sentence of each step. Fails when the page
    // does not load, throws before its first step is shown, or does not define its steps.
    func load(_ page: String) async throws -> [String] {
        handler.library = try await ModelLibrary.load(from: bundle, page: page)
        try Task.checkCancellation()
        let rules = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "umi-model-box", encodedContentRuleList: ModelBox.rules
        )
        try Task.checkCancellation()
        if let rules {
            webView.configuration.userContentController.add(rules)
        }
        // A stop that came while the rules compiled left no navigation to cancel; a stopped scene never loads.
        guard !isStopped else { throw CancellationError() }
        try await navigate()
        try Task.checkCancellation()
        let report = try await report()
        try Task.checkCancellation()
        let says = try validated(report)
        stepCount = says.count
        try await showFirstStep()
        try Task.checkCancellation()
        driving = Task { [weak self, targets] in
            for await target in targets {
                guard let self else { return }
                await showSteps(upTo: target)
            }
        }
        logger.notice("The model page loaded: \(says.count, privacy: .public) steps, no error before its first frame")
        return says
    }

    // The steps up to this one are shown, each once and in order, as the voice reaches them.
    func show(upTo step: Int) {
        targetContinuation.yield(min(step, stepCount))
    }

    // The page is shown, from behind the board's "Building…" look, when the voice reaches its first sentence.
    func uncover() {
        webView.alphaValue = 1
    }

    func stop() {
        isStopped = true
        webView.stopLoading()
        finishLoading(with: CancellationError())
        driving?.cancel()
        driving = nil
        targetContinuation.finish()
    }

    // Step 1 is shown while the page is still covered, so a page that breaks on it fails like one that breaks on its
    // first frame, before any sentence is spoken; the voice's first reveal then has nothing left to call.
    private func showFirstStep() async throws {
        let isShown = await evaluate(ModelBox.showStep, arguments: ["step": 1]) as? Bool ?? false
        let errors = await evaluate(ModelBox.settle, arguments: [:]) as? Int ?? 1
        guard isShown, errors == 0 else {
            logger.error(
                """
                The model page broke on its first step: shown \(isShown, privacy: .public), \
                errors \(errors, privacy: .public)
                """
            )
            throw ModelSceneFailure.brokeBeforeFirstStep
        }
        shownSteps = 1
        logger.notice("The model page showed step 1 behind its cover, no error")
    }

    private func showSteps(upTo target: Int) async {
        while shownSteps < target, !Task.isCancelled {
            shownSteps += 1
            let step = shownSteps
            let isShown = await evaluate(ModelBox.showStep, arguments: ["step": step]) as? Bool ?? false
            let errors = await evaluate(ModelBox.errorCount, arguments: [:]) as? Int ?? 0
            logger.notice(
                """
                The model page showed step \(step, privacy: .public): ok \(isShown, privacy: .public), \
                errors so far \(errors, privacy: .public)
                """
            )
        }
    }

    private func navigate() async throws {
        guard let url = ModelLibrary.pageURL else { throw ModelSceneFailure.didNotLoad }
        let limit = Task { [weak self] in
            try await Task.sleep(for: Self.loadLimit)
            self?.finishLoading(with: ModelSceneFailure.timedOut)
        }
        defer { limit.cancel() }
        try await withCheckedThrowingContinuation { continuation in
            loading = continuation
            webView.load(URLRequest(url: url))
        }
    }

    private func finishLoading(with error: (any Error)?) {
        guard let continuation = loading else { return }
        loading = nil
        if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }

    private struct Report: Decodable {
        let errors: Int
        let valid: Bool
        let says: [String?]
    }

    private func report() async throws -> Report {
        guard let text = await evaluate(ModelBox.check, arguments: [:]) as? String,
              let report = try? JSONDecoder().decode(Report.self, from: Data(text.utf8)) else {
            throw ModelSceneFailure.unreadableSteps
        }
        return report
    }

    private func validated(_ report: Report) throws -> [String] {
        guard report.errors == 0 else {
            logger.error("The model page threw \(report.errors, privacy: .public) errors before its first step")
            throw ModelSceneFailure.brokeBeforeFirstStep
        }
        guard report.valid, !report.says.isEmpty, report.says.count <= Self.mostSteps else {
            throw ModelSceneFailure.noSteps
        }
        let says = report.says.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard says.count == report.says.count, says.allSatisfy({ !$0.isEmpty && $0.count <= Self.longestSay }) else {
            throw ModelSceneFailure.unreadableSteps
        }
        return says
    }

    private func evaluate(_ script: String, arguments: [String: Any]) async -> Any? {
        do {
            return try await webView.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: .page)
        } catch is CancellationError {
            return nil
        } catch {
            let code = (error as NSError).code
            logger.error("The model page could not be asked: error \(code, privacy: .public)")
            return nil
        }
    }

    // Only the page Umi loaded is ever shown, once; a link, a form, a frame or a script asking for another page gets
    // nothing.
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard !hasNavigated, navigationAction.targetFrame?.isMainFrame == true,
              navigationAction.request.url == ModelLibrary.pageURL else { return .cancel }
        hasNavigated = true
        return .allow
    }

    // A page that asks for a window of its own gets none.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        finishLoading(with: nil)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        finishLoading(with: ModelSceneFailure.didNotLoad)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation?,
        withError error: any Error
    ) {
        finishLoading(with: ModelSceneFailure.didNotLoad)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        logger.error("The model page's web process ended")
        finishLoading(with: ModelSceneFailure.didNotLoad)
    }
}
