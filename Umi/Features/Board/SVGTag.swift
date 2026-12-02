nonisolated struct SVGTag {
    struct Attribute {
        let name: String
        let value: String
    }

    let name: String
    let attributes: [Attribute]
    let isSelfClosing: Bool

    func value(of name: String) -> String? {
        attributes.first { $0.name == name }?.value
    }
}

nonisolated enum SVGToken {
    case text(String)
    case start(SVGTag)
    case end(String)
    case ignored
}
