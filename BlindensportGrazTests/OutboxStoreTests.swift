import XCTest
import SwiftData
@testable import BlindensportGraz

/// The outbox has its own store file, so wiping the main store (when it can't
/// be opened) keeps unsent changes. Rows earlier versions queued in the main
/// store move over once. No network.
@MainActor
final class OutboxStoreTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "OutboxStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func mainContainer(at url: URL) throws -> ModelContainer {
        let config = ModelConfiguration(schema: AppModelSchema.schema, url: url, cloudKitDatabase: .none)
        return try ModelContainer(for: AppModelSchema.schema, configurations: [config])
    }

    private func enqueue(_ name: String, payload: Data = Data([1]), in context: ModelContext) -> Date {
        PendingPush.enqueue(in: context, operation: PendingPush.saveOperation, recordType: "events",
                            recordName: name, payload: payload)
    }

    // MARK: - Separate file

    func testOutboxStoreIsNotTheMainStoreFile() {
        XCTAssertNotEqual(OutboxStore.defaultURL.standardizedFileURL,
                          AppModelSchema.configuration.url.standardizedFileURL)
    }

    /// The reset path deletes the main store's files; queued changes in the
    /// outbox store are still there afterwards.
    func testUnsentChangesSurviveWipingTheMainStore() throws {
        let mainURL = folder.appending(path: "default.store")
        let outboxURL = folder.appending(path: "Outbox.store")
        do {
            _ = try mainContainer(at: mainURL)
            let outbox = try XCTUnwrap(OutboxStore.makeContainer(url: outboxURL))
            _ = enqueue("A", in: ModelContext(outbox))
        }

        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: mainURL.path + suffix))
        }

        let reopened = try XCTUnwrap(OutboxStore.makeContainer(url: outboxURL))
        XCTAssertEqual(PendingPush.all(in: ModelContext(reopened)).map(\.recordName), ["A"])
    }

    func testAnUnreadableOutboxStoreIsReplacedNotFatal() throws {
        let outboxURL = folder.appending(path: "Outbox.store")
        try Data("kein SQLite".utf8).write(to: outboxURL)

        let container = try XCTUnwrap(OutboxStore.makeContainer(url: outboxURL))

        XCTAssertEqual(PendingPush.count(in: ModelContext(container)), 0)
    }

    // MARK: - Moving rows from earlier versions

    func testLegacyRowsMoveWithTheirPayloadAndVersion() throws {
        let main = ModelContext(try mainContainer(at: folder.appending(path: "default.store")))
        let outbox = ModelContext(try XCTUnwrap(OutboxStore.makeContainer(url: folder.appending(path: "Outbox.store"))))
        let version = enqueue("A", payload: Data([4, 2]), in: main)
        PendingPush.enqueue(in: main, operation: PendingPush.deleteOperation, recordType: "teams",
                            recordName: "B", payload: Data())

        XCTAssertEqual(OutboxStore.moveLegacyRows(from: main, to: outbox), 2)

        XCTAssertEqual(PendingPush.count(in: main), 0, "moved rows leave the main store")
        let rows = PendingPush.all(in: outbox)
        XCTAssertEqual(Set(rows.map(\.recordName)), ["A", "B"])
        let a = try XCTUnwrap(rows.first { $0.recordName == "A" })
        XCTAssertEqual(a.payloadData, Data([4, 2]))
        XCTAssertEqual(a.enqueuedAt, version, "the version stamp must survive, or a running send could clear it")
        XCTAssertEqual(rows.first { $0.recordName == "B" }?.operation, PendingPush.deleteOperation)
    }

    func testMovingTwiceMovesNothingTheSecondTime() throws {
        let main = ModelContext(try mainContainer(at: folder.appending(path: "default.store")))
        let outbox = ModelContext(try XCTUnwrap(OutboxStore.makeContainer(url: folder.appending(path: "Outbox.store"))))
        _ = enqueue("A", in: main)

        OutboxStore.moveLegacyRows(from: main, to: outbox)

        XCTAssertEqual(OutboxStore.moveLegacyRows(from: main, to: outbox), 0)
        XCTAssertEqual(PendingPush.count(in: outbox), 1)
    }

    func testANewerOutboxEntryWinsOverALegacyOne() throws {
        let main = ModelContext(try mainContainer(at: folder.appending(path: "default.store")))
        let outbox = ModelContext(try XCTUnwrap(OutboxStore.makeContainer(url: folder.appending(path: "Outbox.store"))))
        _ = enqueue("A", payload: Data([1]), in: main)
        _ = enqueue("A", payload: Data([9]), in: outbox)

        XCTAssertEqual(OutboxStore.moveLegacyRows(from: main, to: outbox), 0)

        XCTAssertEqual(PendingPush.all(in: outbox).map(\.payloadData), [Data([9])])
        XCTAssertEqual(PendingPush.count(in: main), 0)
    }

    // MARK: - SupabaseSync routing

    func testSyncQueuesInTheOutboxStoreAndReadsFilesFromTheMainStore() throws {
        let mainContainer = try mainContainer(at: folder.appending(path: "default.store"))
        let outboxContainer = try XCTUnwrap(OutboxStore.makeContainer(url: folder.appending(path: "Outbox.store")))
        let sync = SupabaseSync()
        sync.modelContainer = mainContainer
        sync.outboxContainer = outboxContainer

        _ = enqueue("\(UUID())", in: ModelContext(mainContainer))
        let queuedInOutbox = UUID()
        _ = enqueue(queuedInOutbox.uuidString, in: ModelContext(outboxContainer))
        XCTAssertTrue(sync.hasPendingPush(queuedInOutbox))

        let receipt = ExpenseReceipt(id: UUID(), imageData: Data([7]), uploadedBy: "u", uploadedAt: .now,
                                     note: "Taxi", month: 11, year: 2026, tournament: nil)
        let main = ModelContext(mainContainer)
        main.insert(receipt)
        try main.save()
        XCTAssertEqual(sync.localFileData(table: "expense_receipts", id: receipt.id), Data([7]))
    }
}
