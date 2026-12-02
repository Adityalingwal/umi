import Foundation

nonisolated enum SVGText {
    private static let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'"]

    // Entities the drawing may use; any other "&" stays a plain character.
    static func decoded(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = Substring(text)
        while let ampersand = rest.firstIndex(of: "&") {
            result += rest[..<ampersand]
            rest = rest[ampersand...]
            guard let semicolon = rest.firstIndex(of: ";"), rest.distance(from: rest.startIndex, to: semicolon) <= 10,
                  let character = entity(String(rest[rest.index(after: rest.startIndex)..<semicolon])) else {
                result += "&"
                rest = rest.dropFirst()
                continue
            }
            result += character
            rest = rest[rest.index(after: semicolon)...]
        }
        return result + rest
    }

    static func escaped(_ text: String, inAttribute: Bool = false) -> String {
        var result = text
            .replacing("&", with: "&amp;")
            .replacing("<", with: "&lt;")
            .replacing(">", with: "&gt;")
        if inAttribute {
            result = result.replacing("\"", with: "&quot;")
        }
        return result
    }

    private static func entity(_ name: String) -> String? {
        if let character = named[name] {
            return character
        }
        guard name.hasPrefix("#") else { return nil }
        let digits = name.dropFirst()
        let code = digits.first == "x" || digits.first == "X"
            ? UInt32(digits.dropFirst(), radix: 16)
            : UInt32(digits, radix: 10)
        guard let code, let scalar = Unicode.Scalar(code), !scalar.properties.isDefaultIgnorableCodePoint,
              scalar.value >= 0x20 || scalar.value == 0x09 || scalar.value == 0x0A else { return nil }
        return String(Character(scalar))
    }
}
