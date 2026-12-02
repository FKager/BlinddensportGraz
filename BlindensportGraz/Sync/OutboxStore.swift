import Foundation
import SwiftData
import os

/// The `PendingPush` outbox lives in its own store file, next to the main
/// store. When the main store can't be opened and is wiped
/// (`BlindensportGrazApp.init`), unsent changes survive and are sent on the
/// next sync: queued saves carry the whole row, deletes need nothing local,
/// and uploads whose file went with the wipe are dropped by `drainOutbox`.
///
/// `PendingPush` stays in `AppModelSchema` too, so rows queued by earlier
/// versions can be read from the main store and moved here once
/// (`moveLegacyRows`).
enum OutboxStore {
    static let schema = Schema([PendingPush.self])

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Outbox.store")
    }

    static func configuration(url: URL = defaultURL) -> ModelConfiguration {
        if UITestMode.isActive {
            return ModelConfiguration("Outbox", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        return ModelConfiguration("Outbox", schema: schema, url: url, cloudKitDatabase: .none)
    }

    private static let logger = Logger(subsystem: "it.a11y.BlindensportGraz", category: "OutboxStore")

    /// Opens the outbox store. If it can't be opened, it is wiped and opened
    /// again (its rows are lost, the main store is untouched); nil only if
    /// even that fails — the app then runs without a durable outbox.
    static func makeContainer(url: URL = defaultURL) -> ModelContainer? {
        let config = configuration(url: url)
        // An explicit store URL doesn't create its folder; on a fresh install
        // Application Support may not exist yet.
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            logger.error("Outbox store failed to open (\(String(describing: error), privacy: .public)) — wiping it.")
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
            do {
                return try ModelContainer(for: schema, configurations: [config])
            } catch {
                logger.error("Outbox store unusable after wipe: \(String(describing: error), privacy: .public)")
                return nil
            }
        }
    }

    /// Moves rows that earlier versions queued in the main store into the
    /// outbox store, keeping operation, payload and version stamp. A record
    /// already queued in the outbox keeps its (newer) entry. Returns the
    /// number of rows moved; safe to call on every launch.
    @discardableResult
    static func moveLegacyRows(from main: ModelContext, to outbox: ModelContext) -> Int {
        let legacy = PendingPush.all(in: main)
        guard !legacy.isEmpty else { return 0 }
        var moved = 0
        for row in legacy {
            let name = row.recordName, type = row.recordType
            let existing = (try? outbox.fetchCount(FetchDescriptor<PendingPush>(
                predicate: #Predicate { $0.recordName == name && $0.recordType == type }))) ?? 0
            if existing == 0 {
                let copy = PendingPush(recordType: row.recordType, recordName: row.recordName,
                                       operation: row.operation, payloadData: row.payloadData)
                copy.enqueuedAt = row.enqueuedAt
                copy.attemptCount = row.attemptCount
                copy.lastAttemptAt = row.lastAttemptAt
                copy.lastError = row.lastError
                outbox.insert(copy)
                moved += 1
            }
        }
        // Save the copies before removing the originals, so a failure in
        // between can only leave a duplicate, never lose a row.
        do {
            try outbox.save()
        } catch {
            logger.error("Moving queued changes to the outbox store failed: \(String(describing: error), privacy: .public)")
            outbox.rollback()
            return 0
        }
        for row in legacy { main.delete(row) }
        try? main.save()
        if moved > 0 { logger.info("Moved \(moved) queued change(s) into the outbox store.") }
        return moved
    }
}
