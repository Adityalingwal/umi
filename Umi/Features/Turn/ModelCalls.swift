// What a build asks of its brain: the second call, and for a change the kept page that call starts from.
struct ModelCalls {
    let base: (() async -> ModelPage?)?
    let make: (ModelRequest) -> AsyncThrowingStream<String, any Error>
}
