// The turn never began: Codex refused `turn/start`, its connection ended, or the thread closed before any text came.
struct CodexTurnNotStarted: Error {}
