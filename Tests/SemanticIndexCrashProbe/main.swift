import Foundation
import GRDB

/// Processus enfant : tient une transaction SQLite ouverte jusqu'à SIGKILL (slice 041 T012).
/// Arguments : `<db-path>` `<sync-file-path>`
enum ProbeFailure: Error {
    case usage
    case open(String)
}

@main
struct SemanticIndexCrashProbe {
    static func main() {
        do {
            try run()
            exit(0)
        } catch {
            fputs("probe error: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func run() throws {
        var args = CommandLine.arguments
        _ = args.removeFirst()
        guard args.count == 3 else { throw ProbeFailure.usage }
        let dbPath = args[0]
        let syncPath = args[1]
        let assetID = Int64(args[2])!
        var config = Configuration()
        config.foreignKeysEnabled = true
        let queue: DatabaseQueue
        do {
            queue = try DatabaseQueue(path: dbPath, configuration: config)
        } catch {
            throw ProbeFailure.open(String(describing: error))
        }
        try queue.writeWithoutTransaction { db in
            try db.inTransaction {
                try db.execute(sql: """
                    INSERT INTO ai_embedding (
                        asset_id, vector_space_id, state, library_id, rel_path,
                        byte_size, content_mtime, vector, failure_reason, attempt_count,
                        encoding_seq, encoding_session_id, updated_at
                    ) VALUES (?, 'test-mock-deterministic-v1', 'inProgress', 1, 'p/probe.jpg',
                        10, 1.0, NULL, NULL, 0, 1, NULL, ?)
                    ON CONFLICT(asset_id, vector_space_id) DO UPDATE SET
                        state = 'inProgress', vector = NULL, updated_at = excluded.updated_at
                    """, arguments: [assetID, Date().timeIntervalSince1970])
                try Data("ready\n".utf8).write(to: URL(fileURLWithPath: syncPath))
                for _ in 0..<2400 {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                return .commit
            }
        }
    }
}