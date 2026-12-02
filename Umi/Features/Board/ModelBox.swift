import Network
import WebKit

// What closes the box around a 3D model's page, and what Umi adds to it. The page runs here and nowhere else.
enum ModelBox {
    // Nothing may be loaded or sent but what the box serves itself: scripts only from the box and inline, images only
    // made in the page (data and blob), no network call, no frame, no form, no worker, no base address.
    static let policy = [
        "default-src 'none'",
        "script-src \(ModelLibrary.scheme): 'unsafe-inline'",
        "style-src \(ModelLibrary.scheme): 'unsafe-inline'",
        "img-src data: blob:",
        "connect-src 'none'",
        "frame-src 'none'",
        "worker-src 'none'",
        "form-action 'none'",
        "base-uri 'none'"
    ].joined(separator: "; ")

    // A second fence behind the policy: the web view blocks every URL that is not the box's own.
    static let rules = """
        [
          {"trigger": {"url-filter": ".*"}, "action": {"type": "block"}},
          {"trigger": {"url-filter": "^\(ModelLibrary.scheme)://\(ModelLibrary.host)/"},
           "action": {"type": "ignore-previous-rules"}}
        ]
        """

    // Runs before the page's own code, in the page's world and in every frame, the empty ones a script makes too: no
    // WebRTC (it would reach out beside the policy), a count of thrown errors for Umi to read, and, in the page's own
    // window, the import map for the bundled three.js and the board's paper and handwriting font. It has no way to call
    // Umi: Umi only reads what it leaves in the page.
    static var startScript: String {
        let imports = #"{"imports":{"three":"/three/three.module.js","three/addons/":"/three/addons/"}}"#
        let css = """
            html, body { background: \(BoardPaper.modelHex) !important; margin: 0; overflow: hidden; \
            user-select: none; -webkit-user-select: none; } \
            body * { font-family: Noteworthy, "Noteworthy Light", sans-serif !important; } canvas { display: block; }
            """
        return """
            (() => {
              for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection', 'RTCDataChannel']) {
                try { Object.defineProperty(window, name, { value: undefined, configurable: false }); } catch (error) {}
              }
              if (window !== window.top) { return; }
              window.__umiErrors = 0;
              const count = () => { window.__umiErrors += 1; };
              window.addEventListener('error', event => { if (event instanceof ErrorEvent) { count(); } }, true);
              window.addEventListener('unhandledrejection', count);
              const map = document.createElement('script');
              map.type = 'importmap';
              map.textContent = '\(imports)';
              document.documentElement.appendChild(map);
              const style = document.createElement('style');
              style.textContent = `\(css)`;
              document.documentElement.appendChild(style);
            })();
            """
    }

    // Runs in a content world of its own, in every frame: there the page cannot reach the functions it uses, however it
    // changes its own DOM methods. A click on a link, or on anything with an href, does nothing and sends no ping; a
    // connection opens for a link click even when the navigation is cancelled.
    static let guardScript = """
        window.addEventListener('click', event => {
          for (const node of event.composedPath()) {
            if (node.hasAttribute?.('ping')) { node.removeAttribute('ping'); }
            if (node.hasAttribute?.('href')) { event.preventDefault(); }
          }
        }, true);
        """

    static let guardWorld = WKContentWorld.world(name: "umi-box-guard")

    // Waits a few frames, or 2.5 s when there are none, so an error in the first frames is counted.
    private static let waitFrames = """
        await new Promise(resolve => {
          let frames = 0;
          const next = () => { frames += 1; if (frames >= 4) { resolve(); } else { requestAnimationFrame(next); } };
          requestAnimationFrame(next);
          setTimeout(resolve, 2500);
        });
        """

    // After the page has loaded: waits for a first-frame error, then reports what Umi needs.
    static let check = waitFrames + """

        const steps = window.umiSteps;
        const valid = Array.isArray(steps) && typeof window.umiShowStep === 'function';
        return JSON.stringify({
          errors: window.__umiErrors || 0,
          valid: valid,
          says: valid ? steps.map(step => (step && typeof step.say === 'string') ? step.say : null) : []
        });
        """

    // After step 1 was shown while the page is covered: the errors that step brought.
    static let settle = waitFrames + "\nreturn window.__umiErrors || 0;"

    // Umi shows each step itself, as its sentence is spoken.
    static let showStep = """
        try { window.umiShowStep(step); return true; } catch (error) { return false; }
        """

    static let errorCount = "return window.__umiErrors || 0;"

    static func configuration(handler: ModelSchemeHandler) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = deadEndStore()
        configuration.setURLSchemeHandler(handler, forURLScheme: ModelLibrary.scheme)
        configuration.preferences.isTextInteractionEnabled = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.userContentController.addUserScript(
            WKUserScript(source: startScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)
        )
        configuration.userContentController.addUserScript(
            WKUserScript(source: guardScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: guardWorld)
        )
        return configuration
    }

    // Behind the policy and the rules, the network itself: every connection this web view makes goes to a proxy that
    // is not there (this Mac's port 1, which nothing listens on), with no way round it, so even a hint that opens a
    // connection (a preconnect) or looks a name up reaches nothing.
    private static func deadEndStore() -> WKWebsiteDataStore {
        let store = WKWebsiteDataStore.nonPersistent()
        store.proxyConfigurations = [ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: 1))]
        return store
    }
}
