import Foundation
import Testing
@testable import Umi

struct HostileDrawingTests {
    private static let hostile = """
        <?xml version="1.0"?>
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 600" onload="alert(1)">
        <script>alert(1)</script>
        <defs><linearGradient id="sky">
        <stop offset="0" stop-color="#8cf"/><stop offset="1" stop-color="#fff"/></linearGradient></defs>
        <style>@import url(http://other.example/a.css); text { font-family: Other }
        @font-face { font-family: Other; src: url(http://other.example/f.woff) }</style>
        <g data-step="1" data-say="A sky, a link and a picture.">
        <script>alert(2)</script>
        <rect x="20" y="20" width="300" height="200" fill="url(#sky)" onclick="alert(3)"
        style="fill:url(http://other.example/f)"/>
        <image href="http://other.example/p.png" x="0" y="0" width="50" height="50"/>
        <image href="file:///private/picture.png" x="0" y="0" width="50" height="50"/>
        <use href="http://other.example/u.svg#a"/>
        <foreignObject width="10" height="10">
        <div xmlns="http://www.w3.org/1999/xhtml"><img src="http://other.example/i.png"/></div></foreignObject>
        <a href="http://other.example/go" xlink:href="javascript:alert(4)">
        <circle cx="400" cy="100" r="40" fill="green" stroke="url(#image-set-sky)"/></a>
        <rect x="2" y="2" width="9" height="9" mask="image-set('//other.example/m.png' 1x)"
        cursor="image-set('other.example/c.png' 1x), auto"/>
        <rect x="1" y="1" width="9" height="9" xlink:title="t" sodipodi:nodetypes="cc"
        fill="u\\72l(http://other.example/b)"/>
        <text x="40" y="260" font-family="Other" font-size="20">Sky label</text>
        <set attributeName="href" to="javascript:alert(5)"/>
        <animate attributeName="fill" from="red" to="url(http://other.example/c)" dur="2s"
        repeatCount="indefinite"/>
        <animateTransform attributeName="transform" type="rotate" from="0" to="360" dur="4s"
        repeatCount="indefinite"/>
        </g>
        </svg>
        """

    @Test func aDrawingThatAsksToRunOrLoadSomethingKeepsItsShapesAndNothingElse() throws {
        var scanner = SVGScanner()
        for piece in Self.chunks(of: Self.hostile, size: 7) {
            _ = try scanner.add(piece)
        }
        try scanner.end()
        var steps: [DrawingStep] = []
        var definitions: [String] = []
        while let part = scanner.nextPart() {
            switch part {
            case .step(let step): steps.append(step)
            case .definitions(let markup): definitions.append(markup)
            }
        }

        let step = try #require(steps.first)
        #expect(steps.count == 1)
        #expect(step.say == "A sky, a link and a picture.")
        for shape in ["<rect", "<circle", "<text", "Sky label", "<animateTransform"] {
            #expect(step.markup.contains(shape))
        }
        #expect(definitions.joined().contains("<linearGradient"))
        #expect(step.markup.contains("url(#image-set-sky)"))

        let shown = (definitions + [step.markup]).joined().lowercased()
        for banned in [
            "script", "alert", "onload", "onclick", "javascript", "http", "file:", "<image", "<style", "@import",
            "foreignobject", "<img", "<a ", "style=", "xlink", "sodipodi", "font-face", "image-set(", "image(",
            "://", "\\"
        ] {
            #expect(!shown.contains(banned), "\(banned) stayed in the drawing")
        }
        #expect(shown.components(separatedBy: "url(").dropFirst().allSatisfy { $0.hasPrefix("#") })
        #expect(shown.components(separatedBy: "href=").dropFirst().allSatisfy { $0.hasPrefix("\"#") })
    }

    private static func chunks(of text: String, size: Int) -> [String] {
        var pieces: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            pieces.append(String(rest.prefix(size)))
            rest = rest.dropFirst(size)
        }
        return pieces
    }
}
