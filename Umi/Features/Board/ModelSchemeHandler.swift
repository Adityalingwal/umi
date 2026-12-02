import WebKit

// Serves the board's closed box: the model's page and the bundled three.js, and nothing else. Every answer carries the
// content security policy, so the page cannot load or send anything that is not in the box.
final class ModelSchemeHandler: NSObject, WKURLSchemeHandler {
    var library = ModelLibrary()

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, url.scheme == ModelLibrary.scheme, url.host == ModelLibrary.host,
              let data = library.files[url.path],
              let response = HTTPURLResponse(
                  url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers(for: url.path)
              )
        else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    private func headers(for path: String) -> [String: String] {
        let type = path == ModelLibrary.pagePath ? "text/html; charset=utf-8" : "text/javascript; charset=utf-8"
        return ["Content-Type": type, "Content-Security-Policy": ModelBox.policy, "Cache-Control": "no-store"]
    }
}
