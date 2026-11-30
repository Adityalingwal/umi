import Foundation
import GRDB

// A failure of the chat store, by SQLite's result code only: SQLite's message can hold a path or a row's text.
nonisolated struct ChatStoreError: Error, CustomNSError {
    static var errorDomain: String { "ChatStore" }

    let code: Int32
    // The file is not a database, or its pages are damaged; a busy or locked file is not.
    let isDamagedFile: Bool

    var errorCode: Int { Int(code) }

    init(_ error: DatabaseError) {
        code = error.extendedResultCode.rawValue
        isDamagedFile = error.resultCode == .SQLITE_NOTADB || error.resultCode == .SQLITE_CORRUPT
    }
}
