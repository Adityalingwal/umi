import OSLog

// The second call of a 3D model: it asks the picked brain for the page and gives it back whole. It runs in the
// background, apart from any answer; the page is put on the board only once the model is ready and Umi is quiet.
struct ModelAnswer {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    let make: (ModelRequest) -> AsyncThrowingStream<String, any Error>

    func page(for header: ModelHeader, picture: ScreenPicture, base: ModelPage?) async throws -> ModelPage {
        let request = ModelRequest(
            title: header.title,
            brief: header.brief,
            screenJPEG: picture.jpegData,
            screenWidth: picture.width,
            screenHeight: picture.height,
            basePage: base?.html
        )
        let started = ContinuousClock.now
        let briefLength = header.brief.count
        let baseLength = base?.html.count ?? 0
        logger.notice(
            """
            The 3D model's second call starts: a brief of \(briefLength, privacy: .public) characters, \
            a base page of \(baseLength, privacy: .public)
            """
        )
        let page = try await collectPage(from: make(request))
        let seconds = Int((started.duration(to: .now) / .seconds(1)).rounded())
        let length = page.html.count
        logger.notice(
            "The 3D model's page arrived after \(seconds, privacy: .public) s: \(length, privacy: .public) characters"
        )
        return page
    }

    private func collectPage(from answer: AsyncThrowingStream<String, any Error>) async throws -> ModelPage {
        var text = ""
        do {
            for try await piece in answer {
                try Task.checkCancellation()
                text += piece
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            guard !Task.isCancelled else { throw CancellationError() }
            let reason = error is BrainAnswerCut ? "its length limit" : StopReason.text(for: error)
            logger.error("The 3D model's second call failed: \(reason, privacy: .public)")
            throw ModelError.failed
        }
        try Task.checkCancellation()
        guard let page = ModelPage(text) else {
            logger.error("The 3D model's answer was not one HTML page: \(text.count, privacy: .public) characters")
            throw ModelError.failed
        }
        return page
    }
}
