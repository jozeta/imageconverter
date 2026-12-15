import CoreGraphics
import ImageIO
import XCTest
@testable import ImageconverterCore

/// A job run that stops after files were committed but before the ledger is saved (a crash, a forced quit, the
/// command line's second Ctrl-C): what it finished is on the ledger anyway, so the next run doesn't redo it.
final class JobInterruptedRunTests: XCTestCase {
    private var root: URL!
    private var input: URL!
    private var store: JobStore!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: WatchFilter.canonicalPath(try TestImages.tempDir()), isDirectory: true)
        input = root.appendingPathComponent("Drop", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        store = JobStore(directory: root.appendingPathComponent("jobs", isDirectory: true))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func drop(_ name: String, width: Int = 400, height: Int = 200) throws -> URL {
        let url = input.appendingPathComponent(name)
        try TestImages.write(TestImages.make(width: width, height: height), to: url, type: .jpeg, properties: [:])
        return url
    }

    private func job(mode: OutputMode) -> Job {
        let pipeline = Pipeline(steps: [PipelineStep(operation: .resize(ResizeOptions(mode: .percent(50))))],
                                output: OutputSettings(format: .jpeg))
        return Job(name: "J", pipeline: pipeline, presetID: nil, inputs: [input], output: mode, trigger: .watch)
    }

    /// The run's batch only, as `JobRunner.run` does it, then nothing: the process died before the final save.
    private func interruptedRun(_ job: Job) async throws -> BatchReport {
        let selection = JobRunner.select(JobRunner.candidates(for: job, files: nil),
                                         ledger: try store.loadLedger(id: job.id), stableBefore: nil)
        return await JobRunner.process(selection, job: job, pipeline: job.pipeline, store: store, trash: { _ in })
    }

    private func nextRun(_ job: Job) async -> JobRunResult {
        await JobRunner.run(job, store: store, trash: { _ in }, now: { Date().addingTimeInterval(10) })
    }

    func testOverwriteJobInterruptedAfterCommitDoesNotReprocessTheOriginal() async throws {
        let file = try drop("a.jpg")
        let job = job(mode: .overwrite)
        let first = try await interruptedRun(job)
        XCTAssertEqual(first.written.map(\.lastPathComponent), [file.lastPathComponent])
        XCTAssertEqual(ImageLoader.pixelSize(of: file)?.width, 200)

        let second = await nextRun(job)
        XCTAssertNil(second.problem)
        XCTAssertEqual(second.batch.order, [], "the replaced original is the job's own output")
        XCTAssertEqual(second.unchanged, 1)
        XCTAssertEqual(ImageLoader.pixelSize(of: file)?.width, 200, "resized once, not twice")
    }

    func testSameFolderOutputsOfAnInterruptedRunAreNotInputs() async throws {
        try drop("a.jpg")
        try drop("b.jpg")
        let job = job(mode: .sameFolder(suffix: "_small"))
        let first = try await interruptedRun(job)
        XCTAssertEqual(first.written.count, 2)

        let second = await nextRun(job)
        XCTAssertNil(second.problem)
        XCTAssertEqual(second.batch.order, [], "neither the sources nor their outputs are processed again")
        XCTAssertEqual(second.unchanged, 4)
        let names = try FileManager.default.contentsOfDirectory(atPath: input.path).sorted()
        XCTAssertEqual(names, ["a.jpg", "a_small.jpg", "b.jpg", "b_small.jpg"])
    }

    func testACompletedRunLeavesNoLogAndRecordsAsBefore() async throws {
        let file = try drop("a.jpg")
        let before = try XCTUnwrap(FileFingerprint.of(file.resolvingSymlinksInPath()))
        let job = job(mode: .sameFolder(suffix: "_small"))
        let result = await nextRun(job)
        XCTAssertEqual(result.batch.written.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.ledgerLogURL(for: job.id).path))
        let ledger = try store.loadLedger(id: job.id)
        XCTAssertEqual(ledger.fingerprints, [before])
        XCTAssertEqual(ledger.outputFingerprints, result.batch.written.compactMap(FileFingerprint.of))
    }

    func testAFailedItemIsNotLoggedAsDone() async throws {
        let bad = input.appendingPathComponent("bad.jpg")
        try Data("not an image".utf8).write(to: bad)
        let job = job(mode: .overwrite)
        _ = try await interruptedRun(job)
        let ledger = try store.loadLedger(id: job.id)
        XCTAssertEqual(ledger.count, 0)
        XCTAssertEqual(ledger.outputCount, 0)
    }
}

/// The per-item log itself (`jobs/<id>.ledger.log`).
final class LedgerLogTests: XCTestCase {
    private var root: URL!
    private var store: JobStore!
    private let id = UUID()

    override func setUpWithError() throws {
        root = try TestImages.tempDir()
        store = JobStore(directory: root.appendingPathComponent("jobs", isDirectory: true))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private let source = FileFingerprint(path: "/x/a.jpg", size: 10, modified: 1)
    private let output = FileFingerprint(path: "/x/a_small.jpg", size: 5, modified: 2)

    func testLoggedItemsAreOnTheLoadedLedger() throws {
        try store.logCompletedItem(id: id, processed: source, outputs: [output])
        let ledger = try store.loadLedger(id: id)
        XCTAssertTrue(ledger.isSettled(source))
        XCTAssertTrue(ledger.isSettled(output))
        XCTAssertEqual(ledger.count, 1)
        XCTAssertEqual(ledger.outputCount, 1)
    }

    func testSavingMergesTheLogAndRemovesIt() throws {
        try store.logCompletedItem(id: id, processed: source, outputs: [output])
        try store.updateLedger(id: id) { _ in }
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.ledgerLogURL(for: id).path))
        XCTAssertTrue(try store.loadLedger(id: id).isSettled(source))
    }

    func testResetForgetsTheLogToo() throws {
        try store.logCompletedItem(id: id, processed: source, outputs: [output])
        try store.resetLedger(id: id)
        XCTAssertEqual(try store.loadLedger(id: id).count, 0)
        XCTAssertEqual(try store.loadLedger(id: id).outputCount, 0)
    }

    func testRebaseMovesLoggedItems() throws {
        try store.logCompletedItem(id: id, processed: source, outputs: [output])
        try store.rebaseLedger(id: id, moves: [(from: URL(fileURLWithPath: "/x"), to: URL(fileURLWithPath: "/y"))])
        let ledger = try store.loadLedger(id: id)
        XCTAssertEqual(ledger.fingerprints.map(\.path), ["/y/a.jpg"])
        XCTAssertEqual(ledger.outputFingerprints.map(\.path), ["/y/a_small.jpg"])
    }

    func testATornLastLineIsIgnored() throws {
        try store.logCompletedItem(id: id, processed: source, outputs: [])
        let handle = try FileHandle(forWritingTo: store.ledgerLogURL(for: id))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"processed":{"path":"/x/b.jpg","si"#.utf8))
        try handle.close()
        let ledger = try store.loadLedger(id: id)
        XCTAssertEqual(ledger.fingerprints, [source])
    }

    /// A torn last line (a crash or a short write) is cut off by the next append instead of being joined to it.
    func testAnAppendAfterATornLineKeepsTheLedgerReadable() throws {
        try store.logCompletedItem(id: id, processed: source, outputs: [])
        let handle = try FileHandle(forWritingTo: store.ledgerLogURL(for: id))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"processed":{"path":"/x/b.jpg","si"#.utf8))
        try handle.close()
        let second = FileFingerprint(path: "/x/c.jpg", size: 3, modified: 4)

        try store.logCompletedItem(id: id, processed: second, outputs: [output])

        let ledger = try store.loadLedger(id: id)
        XCTAssertEqual(Set(ledger.fingerprints.map(\.path)), ["/x/a.jpg", "/x/c.jpg"])
        XCTAssertTrue(ledger.isSettled(output))
        XCTAssertNoThrow(try store.updateLedger(id: id) { _ in })
    }

    func testACorruptCompleteLineMakesTheLedgerUnreadable() throws {
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("{\"processed\":{\"path\":\"relative\",\"size\":1,\"modified\":1},\"outputs\":[]}\n".utf8)
            .write(to: store.ledgerLogURL(for: id))
        XCTAssertThrowsError(try store.loadLedger(id: id))
        try store.resetLedger(id: id)
        XCTAssertEqual(try store.loadLedger(id: id).count, 0)
    }
}
