import Foundation

// What a question is given from the chat it was asked in, and from no other chat: that chat's earlier exchanges, the
// files its follow-ups are asked with, and the job started from it in this run. The one exception: a chat the 30-minute
// rule started is also given the last exchanges of the chat it started after.
struct QuestionContext {
    let earlierExchanges: [Exchange]
    let previousChatExchanges: [Exchange]
    let files: [GivenFiles.Given]
    let job: Job?

    // The jobs are those that may be told to a question, newest first.
    init(for question: QuestionPlace, conversation: Conversation, files: GivenFiles, jobs: [Job]) {
        earlierExchanges = conversation.exchanges(inChat: question.chatID)
        previousChatExchanges = conversation.previousChatExchanges(forChat: question.chatID)
        self.files = files.files(for: question, hasAnswer: conversation.hasAnswer)
        job = jobs.first { $0.chatID == question.chatID }
    }

    var jobBrief: String? {
        job.map(JobBrief.text(for:))
    }
}
