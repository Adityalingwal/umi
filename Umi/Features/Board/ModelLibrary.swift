import Foundation

// Everything a model's page can be given: itself and the bundled three.js with its addons, each by the one path the
// page's import map names. No other path is served, so a page cannot read a file of the Mac through the board.
nonisolated struct ModelLibrary: Sendable {
    static let scheme = "umi-model"
    static let host = "board"
    static let pagePath = "/page.html"

    private static let resources = [
        "/three/three.module.js": "three.module.js",
        "/three/addons/controls/OrbitControls.js": "OrbitControls.js",
        "/three/addons/renderers/CSS2DRenderer.js": "CSS2DRenderer.js",
        "/three/addons/geometries/RoundedBoxGeometry.js": "RoundedBoxGeometry.js",
        "/three/addons/utils/BufferGeometryUtils.js": "BufferGeometryUtils.js"
    ]

    let files: [String: Data]

    static var pageURL: URL? {
        URL(string: "\(scheme)://\(host)\(pagePath)")
    }

    init(files: [String: Data] = [:]) {
        self.files = files
    }

    @concurrent
    static func load(from bundle: Bundle, page: String) async throws -> ModelLibrary {
        var files = [pagePath: Data(page.utf8)]
        for (path, name) in resources {
            guard let url = bundle.url(forResource: name, withExtension: nil) else {
                throw ModelSceneFailure.libraryMissing
            }
            files[path] = try Data(contentsOf: url)
        }
        return ModelLibrary(files: files)
    }
}
