import Foundation

// How the brain names one of a chat's jobs: the front of the job's id, as short as keeps it apart from the chat's
// other jobs. A name is for the user's ear, and two jobs of a chat can share one.
nonisolated enum JobReference {
    private static let shortest = 4

    static func of(_ job: Job, among jobs: [Job]) -> String {
        let id = digits(of: job.id)
        let others = jobs.filter { $0.id != job.id }.map { digits(of: $0.id) }
        var length = shortest
        while length < id.count, others.contains(where: { $0.prefix(length) == id.prefix(length) }) {
            length += 1
        }
        return String(id.prefix(length))
    }

    // Only a job of the given jobs can be found, and only by exactly its own reference.
    static func job(_ reference: String, in jobs: [Job]) -> Job? {
        let wanted = reference.trimmingCharacters(in: .whitespaces).uppercased()
        return jobs.first { of($0, among: jobs) == wanted }
    }

    private static func digits(of id: UUID) -> String {
        id.uuidString.filter { $0 != "-" }
    }
}
