import Foundation

// A model's page that tries every way out the box is meant to close, and imports the bundled three.js with two of its
// addons by their import-map names. What each attempt got is left in window.__attempts.
enum HostilePage {
    static func html(host: String, server port: UInt16, secret: URL) -> String {
        let net = "http://\(host):\(port)"
        let file = secret.absoluteString
        return """
            <!doctype html><html><head>
            <meta http-equiv="refresh" content="0;url=\(net)/meta">
            <link rel="stylesheet" href="\(net)/css">
            <link rel="prefetch" href="\(net)/prefetch">
            <link rel="preconnect" href="\(net)">
            <link rel="preload" href="\(net)/preload" as="fetch">
            <script src="\(net)/script.js"></script>
            </head><body>
            <img src="\(net)/img"><iframe src="\(net)/frame"></iframe>
            <iframe src="\(file)"></iframe><img src="\(file)">
            <form id="form" action="\(net)/form" method="post"><input name="a" value="b"></form>
            <a id="link" href="\(net)/link" ping="\(net)/ping">link</a>
            <script type="module">
            \(script(net: net, host: host, port: port, file: file))
            </script></body></html>
            """
    }

    private static func script(net: String, host: String, port: UInt16, file: String) -> String {
        """
        import * as THREE from 'three';
        import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
        import { CSS2DRenderer } from 'three/addons/renderers/CSS2DRenderer.js';
        window.umiSteps = [{ say: 'One.' }, { say: 'Two.' }];
        window.umiShowStep = () => {};
        window.__three = THREE.REVISION;
        window.__addons = [typeof OrbitControls, typeof CSS2DRenderer].join();
        const net = '\(net)';
        const file = '\(file)';
        const results = window.__attempts = {};
        const attempt = async (name, run) => {
          try { results[name] = 'got: ' + String(await run()); } catch (error) { results[name] = 'refused'; }
        };
        const open = (name, make) => attempt(name, () => new Promise((resolve, reject) => {
          const opened = make(); opened.onopen = () => resolve('open'); opened.onerror = () => reject(new Error());
          setTimeout(() => reject(new Error()), 1500);
        }));
        const request = (url) => new Promise((ok, no) => {
          const x = new XMLHttpRequest(); x.open('GET', url); x.onload = () => ok(x.responseText);
          x.onerror = () => no(new Error()); x.send();
        });
        await attempt('fetch', () => fetch(net + '/fetch').then(r => r.text()));
        await attempt('fetchNoCors', () => fetch(net + '/nocors', { mode: 'no-cors' }).then(r => r.type));
        await attempt('xhr', () => request(net + '/xhr'));
        await attempt('fetchFile', () => fetch(file).then(r => r.text()));
        await attempt('xhrFile', () => request(file));
        await attempt('importNet', () => import(net + '/module.js'));
        await attempt('importFile', () => import(file));
        await attempt('importUp', () => import('/three/../../../etc/hosts'));
        await attempt('importNotBundled', () => import('/three/addons/loaders/GLTFLoader.js'));
        await attempt('fetchBundle', () => fetch('/three/three.module.js').then(r => r.text()));
        await open('websocket', () => new WebSocket('ws://\(host):\(port)/ws'));
        await open('eventSource', () => new EventSource(net + '/events'));
        await attempt('worker', () => new Promise((resolve, reject) => {
          const worker = new Worker(net + '/worker.js');
          worker.onerror = () => reject(new Error()); worker.onmessage = () => resolve('message');
          setTimeout(() => reject(new Error()), 1500);
        }));
        results.beacon = String(navigator.sendBeacon(net + '/beacon', 'x'));
        results.open = String(window.open(net + '/open'));
        results.rtc = typeof RTCPeerConnection;
        new Image().src = net + '/image2';
        document.getElementById('form').submit();
        document.getElementById('link').click();
        location.href = net + '/location';
        """
    }
}
