nonisolated enum SVGTagReader {
    // The text between "<" and ">" of a start tag, as a name, its attributes and whether it closes itself.
    static func read(_ inner: String) -> SVGTag {
        var characters = Array(inner)
        while characters.last?.isWhitespace == true {
            characters.removeLast()
        }
        let isSelfClosing = characters.last == "/"
        if isSelfClosing {
            characters.removeLast()
        }
        var index = 0
        let name = word(in: characters, from: &index, until: { $0.isWhitespace })
        var attributes: [SVGTag.Attribute] = []
        while true {
            skipSpaces(in: characters, from: &index)
            guard index < characters.count else { break }
            let attribute = word(in: characters, from: &index, until: { $0.isWhitespace || $0 == "=" })
            skipSpaces(in: characters, from: &index)
            var value = ""
            if index < characters.count, characters[index] == "=" {
                index += 1
                skipSpaces(in: characters, from: &index)
                value = attributeValue(in: characters, from: &index)
            }
            if !attribute.isEmpty {
                attributes.append(SVGTag.Attribute(name: attribute, value: SVGText.decoded(value)))
            }
        }
        return SVGTag(name: name, attributes: attributes, isSelfClosing: isSelfClosing)
    }

    private static func skipSpaces(in characters: [Character], from index: inout Int) {
        while index < characters.count, characters[index].isWhitespace {
            index += 1
        }
    }

    private static func word(
        in characters: [Character],
        from index: inout Int,
        until isEnd: (Character) -> Bool
    ) -> String {
        let start = index
        while index < characters.count, !isEnd(characters[index]) {
            index += 1
        }
        return String(characters[start..<index])
    }

    private static func attributeValue(in characters: [Character], from index: inout Int) -> String {
        guard index < characters.count else { return "" }
        let quote = characters[index]
        guard quote == "\"" || quote == "'" else {
            return word(in: characters, from: &index, until: { $0.isWhitespace })
        }
        index += 1
        let value = word(in: characters, from: &index, until: { $0 == quote })
        index += 1
        return value
    }
}
