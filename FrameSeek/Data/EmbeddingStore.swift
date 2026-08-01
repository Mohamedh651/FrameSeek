import Foundation
import SQLite3

nonisolated private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Persists CLIP image embeddings keyed by PHAsset.localIdentifier, so the whole
/// library only needs to be encoded once and search can run instantly afterward.
///
/// Uses SQLite's C API directly (bundled with iOS, no external package) rather than
/// a wrapper library — avoids depending on Swift Package Manager for something this
/// self-contained. All access is funneled through a private serial queue since a
/// single SQLite connection isn't safe to use from multiple threads at once, and
/// this store is read from both background indexing and search concurrently.
nonisolated final class EmbeddingStore {
    enum StoreError: Error {
        case openFailed(String)
        case sqlFailed(String)
    }

    private let queue = DispatchQueue(label: "com.frameseek.embeddingstore")
    private var db: OpaquePointer?

    init(path: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open(path.path, &handle) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            throw StoreError.openFailed(message)
        }
        db = handle

        try queue.sync {
            try exec("""
            CREATE TABLE IF NOT EXISTS photo_embedding (
                local_identifier TEXT PRIMARY KEY,
                vector BLOB NOT NULL,
                indexed_at REAL NOT NULL
            );
            """)
        }
    }

    deinit {
        sqlite3_close(db)
    }

    private func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
        }
    }

    func save(localIdentifier: String, vector: [Float]) throws {
        try queue.sync {
            var statement: OpaquePointer?
            let sql = "INSERT OR REPLACE INTO photo_embedding (local_identifier, vector, indexed_at) VALUES (?, ?, ?);"
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_text(statement, 1, localIdentifier, -1, SQLITE_TRANSIENT)
            _ = vector.withUnsafeBufferPointer { buffer in
                sqlite3_bind_blob(statement, 2, buffer.baseAddress, Int32(buffer.count * MemoryLayout<Float>.size), SQLITE_TRANSIENT)
            }
            sqlite3_bind_double(statement, 3, Date().timeIntervalSince1970)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    func delete(localIdentifiers: [String]) throws {
        guard !localIdentifiers.isEmpty else { return }
        try queue.sync {
            let placeholders = localIdentifiers.map { _ in "?" }.joined(separator: ",")
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "DELETE FROM photo_embedding WHERE local_identifier IN (\(placeholders));", -1, &statement, nil) == SQLITE_OK else {
                throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }

            for (index, identifier) in localIdentifiers.enumerated() {
                sqlite3_bind_text(statement, Int32(index + 1), identifier, -1, SQLITE_TRANSIENT)
            }

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    func indexedIdentifiers() throws -> Set<String> {
        try queue.sync {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT local_identifier FROM photo_embedding;", -1, &statement, nil) == SQLITE_OK else {
                throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }

            var results = Set<String>()
            while sqlite3_step(statement) == SQLITE_ROW {
                if let cString = sqlite3_column_text(statement, 0) {
                    results.insert(String(cString: cString))
                }
            }
            return results
        }
    }

    func allEmbeddings() throws -> [(id: String, vector: [Float])] {
        try queue.sync {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT local_identifier, vector FROM photo_embedding;", -1, &statement, nil) == SQLITE_OK else {
                throw StoreError.sqlFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }

            var results: [(id: String, vector: [Float])] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let idCString = sqlite3_column_text(statement, 0) else { continue }
                let id = String(cString: idCString)

                guard let blobPointer = sqlite3_column_blob(statement, 1) else { continue }
                let byteCount = Int(sqlite3_column_bytes(statement, 1))
                let floatCount = byteCount / MemoryLayout<Float>.size
                let typedPointer = blobPointer.assumingMemoryBound(to: Float.self)
                let vector = Array(UnsafeBufferPointer(start: typedPointer, count: floatCount))

                results.append((id: id, vector: vector))
            }
            return results
        }
    }

    var count: Int {
        queue.sync { () -> Int in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM photo_embedding;", -1, &statement, nil) == SQLITE_OK else {
                return 0
            }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
            return Int(sqlite3_column_int(statement, 0))
        }
    }
}
