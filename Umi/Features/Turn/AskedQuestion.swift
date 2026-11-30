struct AskedQuestion {
    let id: ChatMessage.ID
    let way: ChatMessage.Way
    let mark: PointerPath?
    // Only the files given with this question; a follow-up has none and is asked with the earlier ones.
    let files: [WaitingFile]
    // The front window's file or page, noted at key-down; a typed question has none.
    let frontDocument: Task<FrontWindowDocument?, Never>?

    // Only a typed question shows its failure in the chat; a spoken one only speaks it.
    var failureShownUnder: ChatMessage.ID? {
        way == .typed ? id : nil
    }
}
