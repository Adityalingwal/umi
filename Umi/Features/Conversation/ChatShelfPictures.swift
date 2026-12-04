import Foundation
import OSLog

// The pasted pictures a chat keeps in its folder: written, taken along to a new chat, and removed.
extension ChatShelf {
    // A file as a question takes it, with an id of its own. A pasted picture is written to its chat's folder then.
    func send(_ file: WaitingFile, inChat chatID: UUID) -> SentFile {
        let fileID = UUID()
        switch file.source {
        case .file(let place):
            return SentFile(id: fileID, name: file.name, place: place)
        case .pastedPicture(let picture):
            // With no database nothing is kept after this run, so the picture is not written.
            let keptPicture = database == nil ? nil : keepPicture(picture, sentAs: fileID, inChat: chatID)
            return SentFile(id: fileID, name: file.name, place: nil, keptPicture: keptPicture)
        }
    }

    // The files a new chat takes along from an earlier chat, each with an id of its own. A kept picture is copied into
    // the new chat's folder, in the line of saves and so before the new chat is first saved; with no database nothing
    // was kept, so a pasted picture has no file to take.
    func takeAlong(_ files: [SentFile], toChat chatID: UUID) -> [SentFile] {
        files.compactMap { file in
            let fileID = UUID()
            if let place = file.place {
                return SentFile(id: fileID, name: file.name, place: place)
            }
            guard let picture = file.keptPicture, database != nil else { return nil }
            let fileExtension = URL(filePath: picture).pathExtension
            let path = ChatStore.keptPicturePath(of: fileID, inChat: chatID, fileExtension: fileExtension)
            afterEarlierSaves { [store, logger] in
                do {
                    try await store.copyKeptPicture(from: picture, to: path)
                    logger.notice("A kept picture was taken along into the new chat's folder")
                } catch {
                    let code = ChatStoreLog.code(of: error)
                    logger.error("A kept picture could not be taken along: \(code, privacy: .public)")
                }
            }
            return SentFile(id: fileID, name: file.name, place: nil, keptPicture: path)
        }
    }

    // Written before the question that takes it is saved, and in the same line as every save, so Clear chat always
    // comes after it. Kept as it was pasted, a PNG or a TIFF.
    private func keepPicture(_ picture: Data, sentAs fileID: UUID, inChat chatID: UUID) -> String {
        let isPNG = picture.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let path = ChatStore.keptPicturePath(of: fileID, inChat: chatID, fileExtension: isPNG ? "png" : "tiff")
        afterEarlierSaves { [store, logger] in
            do {
                try await store.keep(picture, at: path)
                logger.notice("A pasted picture sent with a question was kept in its chat's folder")
            } catch {
                logger.error("A pasted picture could not be kept: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
        return path
    }

    // The pictures of a question that got no answer: they wait again in memory only.
    func removeKeptPictures(at paths: [String]) {
        guard !paths.isEmpty else { return }
        afterEarlierSaves { [store, logger] in
            do {
                try await store.removeKeptPictures(at: paths)
                let count = paths.count
                logger.notice("Kept pictures of a question with no answer were removed: \(count, privacy: .public)")
            } catch {
                logger.error("A kept picture could not be removed: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // Nil for a picture pasted before pictures were kept.
    func source(of file: SentFile) -> SentFile.Source? {
        if let place = file.place {
            return .file(place)
        }
        return file.keptPicture.map { .keptPicture(store.place(ofKeptPicture: $0)) }
    }
}
