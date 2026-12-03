// How Umi should talk to the user, or something about the user.
nonisolated enum MemoryKind: String, CaseIterable, Sendable {
    case rule
    case fact

    var title: String {
        switch self {
        case .rule: "How Umi talks"
        case .fact: "About you"
        }
    }
}
