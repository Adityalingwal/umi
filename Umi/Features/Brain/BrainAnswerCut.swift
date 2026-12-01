// The brain's answer ended early at its length limit: its text so far is the answer, but whatever it asked of Umi's
// chats at its end may have been cut, so no new chat comes from it.
nonisolated struct BrainAnswerCut: Error {}
