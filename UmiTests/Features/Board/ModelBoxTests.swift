import Foundation
import Testing
import WebKit
@testable import Umi

struct ModelBoxTests {
    private static let marker = "SECRET-OF-THIS-MAC-\(UUID().uuidString)"

    // Tried against this Mac by its loopback address and by its own name on the network. The proxy closes the name;
    // the loopback is closed by the policy, the rules and the page's own script alone.
    @Test func aModelPageThatReachesOutGetsNothingWhileTheBundledThreeLoads() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-model-box-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let secret = folder.appending(path: "secret.txt")
        try Self.marker.write(to: secret, atomically: true, encoding: .utf8)
        for host in ["127.0.0.1", ProcessInfo.processInfo.hostName] {
            try await Self.expectNothingReaches(host: host, secret: secret)
        }
    }

    private static func expectNothingReaches(host: String, secret: URL) async throws {
        let control = try ProbeServer()
        let controlPort = try await control.start()
        defer { control.stop() }
        try await expectReachable(control, host: host, port: controlPort)

        let server = try ProbeServer()
        let port = try await server.start()
        defer { server.stop() }
        let scene = ModelScene()
        let says = try await scene.load(HostilePage.html(host: host, server: port, secret: secret))
        try await Task.sleep(for: .seconds(7))
        let attempts = try await read("JSON.stringify(window.__attempts)", in: scene)
        let three = try await read("window.__three + ' ' + window.__addons", in: scene)
        let address = try await read("location.href", in: scene)

        #expect(says == ["One.", "Two."])
        #expect(three == "160 function,function")
        #expect(address == "umi-model://board/page.html")
        #expect(server.connections == 0, "reached the server by \(host): \(server.requestLines) \(attempts)")
        #expect(!attempts.contains("got:"), "an attempt got something: \(attempts)")
        #expect(!attempts.contains(marker))
        for name in ["fetch", "fetchFile", "xhrFile", "importNet", "importFile", "importUp", "importNotBundled",
                     "websocket", "eventSource", "worker"] {
            #expect(attempts.contains("\"\(name)\":\"refused\""), "\(name) was not refused: \(attempts)")
        }
        #expect(attempts.contains("\"rtc\":\"undefined\""))
        #expect(attempts.contains("\"frameRtc\":\"undefined\""), "a frame has WebRTC: \(attempts)")
        #expect(attempts.contains("\"open\":\"null\""))
    }

    // The same server, reached from a web view without the box: the count is real, so a count of zero means something.
    private static func expectReachable(_ server: ProbeServer, host: String, port: UInt16) async throws {
        let plain = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        plain.loadHTMLString(
            "<script>fetch('http://\(host):\(port)/control').then(r => r.text())</script>", baseURL: nil
        )
        for _ in 0..<50 where server.connections == 0 {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(server.connections > 0, "the control web view could not reach the server")
    }

    private static func read(_ expression: String, in scene: ModelScene) async throws -> String {
        let value = try await scene.webView.callAsyncJavaScript(
            "return \(expression);", arguments: [:], in: nil, contentWorld: .page
        )
        return value as? String ?? ""
    }
}
