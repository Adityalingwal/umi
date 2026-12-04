// A thread that gave no answer, and none will come: it was silent, or its connection ended, before any text. A new
// thread is tried once.
struct CodexThreadLost: Error {
    let reason: KeptStartReason
}
