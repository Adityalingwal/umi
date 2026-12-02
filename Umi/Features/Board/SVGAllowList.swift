import Foundation

nonisolated enum SVGAllowList {
    // Shapes, text, gradients and the things they refer to, and SVG animation; nothing that can load or run anything.
    static let elements: Set<String> = [
        "g", "defs", "path", "rect", "circle", "ellipse", "line", "polyline", "polygon", "text", "tspan",
        "linearGradient", "radialGradient", "stop", "clipPath", "mask", "marker", "pattern", "symbol", "use",
        "animate", "animateTransform", "animateMotion", "mpath", "set"
    ]

    // What may stand outside the step groups: the things the steps refer to.
    static let definitions: Set<String> = [
        "defs", "linearGradient", "radialGradient", "clipPath", "mask", "marker", "pattern", "symbol"
    ]

    // Their own children stay, since a link around a shape is only a wrapper.
    static let unwrapped: Set<String> = ["a"]

    private static let animations: Set<String> = ["animate", "animateTransform", "animateMotion", "set"]
    private static let referring: Set<String> = ["use", "mpath", "linearGradient", "radialGradient", "pattern"]
    private static let longestValue = 20_000
    private static let longestName = 40

    // The attributes that stay, with their values, for one element; the rest is never shown.
    static func cleaned(_ attributes: [SVGTag.Attribute], on element: String) -> [SVGTag.Attribute] {
        var kept: [SVGTag.Attribute] = []
        for attribute in attributes {
            let name = attribute.name == "xlink:href" ? "href" : attribute.name
            guard isSafe(name: name, value: attribute.value, on: element) else { continue }
            guard !kept.contains(where: { $0.name == name }) else { continue }
            kept.append(SVGTag.Attribute(name: name, value: attribute.value))
        }
        return kept
    }

    private static func isSafe(name: String, value: String, on element: String) -> Bool {
        guard name.count <= longestName, value.count <= longestValue, isAttributeName(name),
              !value.contains("\\") else { return false }
        let lowered = name.lowercased()
        guard !lowered.hasPrefix("on"), !lowered.hasPrefix("data-"), !lowered.hasPrefix("xmlns"),
              lowered != "style", lowered != "class" else { return false }
        if lowered == "href" {
            return referring.contains(element) && isFragment(value)
        }
        if lowered == "attributename", animations.contains(element), !isSafeTarget(value) {
            return false
        }
        if lowered == "id" {
            return isPlainName(value)
        }
        return hasOnlyLocalReferences(value)
    }

    private static func isSafeTarget(_ target: String) -> Bool {
        let lowered = target.lowercased()
        return !lowered.contains("href") && !lowered.hasPrefix("on") && lowered != "style" && lowered != "class"
    }

    // A name the page's XML reading takes: letters, digits, "-", "_" and ".", from a letter, with no namespace.
    private static func isAttributeName(_ name: String) -> Bool {
        name.first?.isASCII == true && name.first?.isLetter == true && !name.contains(":") && isPlainName(name)
    }

    private static func isPlainName(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy {
            $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || "-_.:".unicodeScalars.contains($0))
        }
    }

    private static func isFragment(_ value: String) -> Bool {
        value.hasPrefix("#") && isPlainName(String(value.dropFirst()))
    }

    // "url(" may only point at an id in the drawing itself; code and imports have no place in a value.
    private static func hasOnlyLocalReferences(_ value: String) -> Bool {
        let lowered = value.lowercased().filter { !$0.isWhitespace }
        let banned = ["javascript:", "data:", "@import", "expression(", "<script", "image-set(", "image(", "://"]
        for word in banned where lowered.contains(word) {
            return false
        }
        var rest = Substring(lowered)
        while let range = rest.range(of: "url(") {
            rest = rest[range.upperBound...]
            let target = rest.drop { $0 == "'" || $0 == "\"" }
            guard target.hasPrefix("#") else { return false }
        }
        return true
    }
}
