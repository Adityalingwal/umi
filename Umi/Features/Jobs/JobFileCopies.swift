import Foundation

// The copies of the user's files a job works from: only the files its request names, put in its work folder before
// it starts, so the job never reaches the originals or any other file.
nonisolated enum JobFileCopies {
    struct Copy: Equatable, Sendable {
        let name: String
        // The given file's name when the copy is Umi's reading of it rather than the file itself.
        let readFrom: String?
    }

    private static let checkedKeys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey]
    private static let reservedNames = [JobInstructions.checklistName, JobInstructions.reportName]

    // Each name must be one of the files the question came with; a name two different files share names none.
    static func chosen(_ names: [String], from offered: [JobUserFile]) -> Result<[JobUserFile], JobStart.Refusal> {
        var chosen: [JobUserFile] = []
        for name in names {
            let matches = Set(offered.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame })
            guard matches.count == 1, let match = matches.first else { return .failure(.fileNotGiven) }
            switch match.source {
            case .pastedPicture: return .failure(.pastedPicture)
            case .unusableKind: return .failure(.fileKind)
            case .file, .text, .pictureJPEG: break
            }
            if !chosen.contains(match) {
                chosen.append(match)
            }
        }
        return .success(chosen)
    }

    // Only a plain file is copied, never a link, an alias or a folder. A copy whose name is taken, by the job's own
    // checklist or report or by an earlier copy, gets a number before its extension. The user's own files are copied
    // first, so one always keeps its name and only a copy Umi made from its reading can get the number.
    @concurrent
    static func copy(_ files: [JobUserFile], into workFolder: URL) async throws -> [Copy] {
        var taken = Set(reservedNames.map { $0.lowercased() })
        var copies: [Copy] = []
        let ownFilesFirst = files.filter(\.isOwnFile) + files.filter { !$0.isOwnFile }
        for file in ownFilesFirst {
            let copy: Copy
            switch file.source {
            case .file(let place):
                copy = Copy(name: freeName(for: place.lastPathComponent, taken: taken), readFrom: nil)
                try copyPlainFile(place, to: workFolder.appending(path: copy.name))
            case .text(let text):
                copy = Copy(name: freeName(for: renamed(file.name, as: "txt"), taken: taken), readFrom: file.name)
                try Data(text.utf8).write(to: workFolder.appending(path: copy.name), options: .withoutOverwriting)
            case .pictureJPEG(let data):
                copy = Copy(name: freeName(for: renamed(file.name, as: "jpg"), taken: taken), readFrom: file.name)
                try data.write(to: workFolder.appending(path: copy.name), options: .withoutOverwriting)
            case .pastedPicture, .unusableKind:
                throw CocoaError(.fileReadUnsupportedScheme)
            }
            taken.insert(copy.name.lowercased())
            copies.append(copy)
        }
        return copies
    }

    // A Finder lock is taken off the copy, so the job's folder can still be removed if the job does not start.
    private static func copyPlainFile(_ place: URL, to copy: URL) throws {
        let source = place.resolvingSymlinksInPath()
        guard isPlainFile(source) else { throw CocoaError(.fileReadNoSuchFile) }
        try FileManager.default.copyItem(at: source, to: copy)
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: copy.path)
        guard isPlainFile(copy) else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func renamed(_ name: String, as suffix: String) -> String {
        ((name as NSString).deletingPathExtension as NSString).appendingPathExtension(suffix) ?? name + "." + suffix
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
