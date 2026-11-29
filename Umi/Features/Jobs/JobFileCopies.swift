import Foundation

// The copies of the user's files a job works from: only the files its request names, put in its work folder before
// it starts, so the job never reaches the originals or any other file.
nonisolated enum JobFileCopies {
    private static let checkedKeys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey]
    private static let reservedNames = [JobInstructions.checklistName, JobInstructions.reportName]

    // Each name must be one of the files the question came with; a name two different files share names none.
    static func chosen(_ names: [String], from offered: [JobUserFile]) -> Result<[URL], JobStart.Refusal> {
        var places: [URL] = []
        for name in names {
            let matches = offered.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            let matchedPlaces = Set(matches.map(\.place))
            guard matchedPlaces.count == 1, let match = matchedPlaces.first else { return .failure(.fileNotGiven) }
            guard let place = match else { return .failure(.pastedPicture) }
            if !places.contains(place) {
                places.append(place)
            }
        }
        return .success(places)
    }

    // Only a plain file is copied, never a link, an alias or a folder. A copy whose name is taken, by the job's own
    // checklist or report or by an earlier copy, gets a number before its extension.
    @concurrent
    static func copy(_ places: [URL], into workFolder: URL) async throws -> [String] {
        var taken = Set(reservedNames.map { $0.lowercased() })
        var names: [String] = []
        for place in places {
            let source = place.resolvingSymlinksInPath()
            guard isPlainFile(source) else { throw CocoaError(.fileReadNoSuchFile) }
            let name = freeName(for: place.lastPathComponent, taken: taken)
            let copy = workFolder.appending(path: name)
            try FileManager.default.copyItem(at: source, to: copy)
            guard isPlainFile(copy) else { throw CocoaError(.fileWriteUnknown) }
            taken.insert(name.lowercased())
            names.append(name)
        }
        return names
    }

    private static func freeName(for name: String, taken: Set<String>) -> String {
        let base = (name as NSString).deletingPathExtension
        let suffix = (name as NSString).pathExtension
        var candidate = name
        var number = 2
        while taken.contains(candidate.lowercased()) {
            candidate = suffix.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(suffix)"
            number += 1
        }
        return candidate
    }

    private static func isPlainFile(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: checkedKeys)
        return values?.isRegularFile == true && values?.isSymbolicLink != true && values?.isAliasFile != true
    }
}
