import XCTest
@testable import ImageconverterCore

/// An original that a failed in-place replace left elsewhere is put back, and a name placeholder this process
/// made on a volume without `RENAME_EXCL` is removed on a forced exit, never anything else.
final class CommitRecoveryTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = try TestImages.tempDir().resolvingSymlinksInPath()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ text: String, to url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func replaceError(originalAt location: Any) -> NSError {
        NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                userInfo: ["NSFileOriginalItemLocationKey": location])
    }

    // MARK: Failed in-place replace (C1)

    func testStrandedOriginalIsMovedBack() throws {
        let destination = root.appendingPathComponent("photo.jpg")
        let stranded = try write("original", to: root.appendingPathComponent("TemporaryItems/x/photo.jpg"))
        let error = replaceError(originalAt: stranded as NSURL)

        let note = FileCommitter.recoverOriginal(after: error, at: destination)

        XCTAssertNil(note)
        XCTAssertEqual(try Data(contentsOf: destination), Data("original".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stranded.path))
    }

    func testStrandedOriginalNamedByAPathIsMovedBack() throws {
        let destination = root.appendingPathComponent("photo.jpg")
        let stranded = try write("original", to: root.appendingPathComponent("tmp/photo.jpg"))
        XCTAssertNil(FileCommitter.recoverOriginal(after: replaceError(originalAt: stranded.path), at: destination))
        XCTAssertEqual(try Data(contentsOf: destination), Data("original".utf8))
    }

    func testStrandedOriginalInUnderlyingErrorIsMovedBack() throws {
        let destination = root.appendingPathComponent("photo.jpg")
        let stranded = try write("original", to: root.appendingPathComponent("tmp/photo.jpg"))
        let outer = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                            userInfo: [NSUnderlyingErrorKey: replaceError(originalAt: stranded as NSURL)])
        XCTAssertNil(FileCommitter.recoverOriginal(after: outer, at: destination))
        XCTAssertEqual(try Data(contentsOf: destination), Data("original".utf8))
    }

    /// Something is at the destination already: nothing is moved or deleted, and the reason names where the original is.
    func testOccupiedDestinationKeepsBothAndSaysWhere() throws {
        let destination = try write("other", to: root.appendingPathComponent("photo.jpg"))
        let stranded = try write("original", to: root.appendingPathComponent("tmp/photo.jpg"))

        let note = FileCommitter.recoverOriginal(after: replaceError(originalAt: stranded as NSURL), at: destination)

        XCTAssertEqual(try Data(contentsOf: destination), Data("other".utf8))
        XCTAssertEqual(try Data(contentsOf: stranded), Data("original".utf8))
        XCTAssertTrue(note?.contains(stranded.path) == true, note ?? "nil")
    }

    func testErrorWithoutTheKeyChangesNothing() throws {
        let destination = try write("original", to: root.appendingPathComponent("photo.jpg"))
        let error = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError)
        XCTAssertNil(FileCommitter.recoverOriginal(after: error, at: destination))
        XCTAssertEqual(try Data(contentsOf: destination), Data("original".utf8))
    }

    /// The commit itself: a replace that fails with the original stranded leaves the original back in place.
    func testCommitPutsTheOriginalBackWhenTheReplaceFails() throws {
        let source = try write("original", to: root.appendingPathComponent("in/photo.jpg"))
        let stranded = root.appendingPathComponent("aside/photo.jpg")
        try FileManager.default.createDirectory(at: stranded.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let failing: FileCommitter.ReplaceItem = { original, _ in
            try FileManager.default.moveItem(at: original, to: stranded)
            throw self.replaceError(originalAt: stranded as NSURL)
        }
        let plan = PlannedOutput(item: InputItem(source: source, relativeDirectory: ""), destination: source,
                                 replacesSource: true, trashesSource: false)

        XCTAssertThrowsError(try FileCommitter.commit(Data("new".utf8), for: plan, replaceItem: failing))
        XCTAssertEqual(try Data(contentsOf: source), Data("original".utf8))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: source.deletingLastPathComponent().path)
        XCTAssertEqual(leftovers, ["photo.jpg"])
    }

    /// The original left under the commit's own temp name with the destination taken: it is given a name the
    /// temp clean-up never touches (`photo (original).jpg`), and the note names that.
    func testOriginalStrandedUnderATempNameGetsAKeptName() throws {
        let destination = try write("other", to: root.appendingPathComponent("photo.jpg"))
        let stranded = try write("original", to: root.appendingPathComponent(".imageconverter-\(UUID().uuidString).tmp"))

        let note = FileCommitter.recoverOriginal(after: replaceError(originalAt: stranded as NSURL), at: destination)

        let kept = root.appendingPathComponent("photo (original).jpg")
        XCTAssertEqual(try Data(contentsOf: kept), Data("original".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stranded.path))
        XCTAssertTrue(note?.contains(kept.path) == true, note ?? "nil")
        FileCommitter.cleanUp(in: [root])
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path))
    }

    /// The kept name never replaces anything: a taken `(original)` name moves on to `(original 2)`.
    func testKeptNameForAStrandedOriginalNeverReplaces() throws {
        let destination = try write("other", to: root.appendingPathComponent("photo.jpg"))
        _ = try write("older", to: root.appendingPathComponent("photo (original).jpg"))
        let stranded = try write("original", to: root.appendingPathComponent(".imageconverter-\(UUID().uuidString).tmp"))

        _ = FileCommitter.recoverOriginal(after: replaceError(originalAt: stranded as NSURL), at: destination)

        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("photo (original).jpg")), Data("older".utf8))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("photo (original 2).jpg")),
                       Data("original".utf8))
    }

    // MARK: Name placeholders (C2)

    /// The forced exit between "create placeholder" and "rename over it" no longer leaves an empty file.
    func testForcedExitBetweenPlaceholderAndRenameRemovesThePlaceholder() throws {
        let temp = try write("new", to: root.appendingPathComponent("out/.temp"))
        let destination = root.appendingPathComponent("out/photo.jpg")
        var sawPlaceholder = false
        _ = try FileCommitter.renameOverPlaceholder(temp, to: destination, beforeRename: {
            sawPlaceholder = FileManager.default.fileExists(atPath: destination.path)
            FileCommitter.removeOwnPlaceholders()
            XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        })
        XCTAssertTrue(sawPlaceholder)
        XCTAssertEqual(FileCommitter.pendingPlaceholderCount, 0)
    }

    func testPlaceholderIsForgottenOnceRenamedOver() throws {
        let temp = try write("new", to: root.appendingPathComponent("out/.temp"))
        let destination = root.appendingPathComponent("out/photo.jpg")
        XCTAssertTrue(try FileCommitter.renameOverPlaceholder(temp, to: destination))
        XCTAssertEqual(FileCommitter.pendingPlaceholderCount, 0)
        FileCommitter.removeOwnPlaceholders()
        XCTAssertEqual(try Data(contentsOf: destination), Data("new".utf8))
    }

    func testRegistryRemovesItsEmptyPlaceholder() throws {
        let registry = PlaceholderRegistry()
        let url = root.appendingPathComponent("a.jpg")
        XCTAssertEqual(registry.create(at: url), 0)
        XCTAssertEqual(registry.count, 1)
        registry.removeAll()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(registry.count, 0)
    }

    func testRegistryNeverRemovesAFileRenamedOverThePlaceholder() throws {
        let registry = PlaceholderRegistry()
        let url = root.appendingPathComponent("a.jpg")
        XCTAssertEqual(registry.create(at: url), 0)
        let other = try write("", to: root.appendingPathComponent("b.jpg"))   // empty too, but another file
        XCTAssertEqual(rename(other.path, url.path), 0)
        registry.removeAll()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testRegistryNeverRemovesAPlaceholderWithContent() throws {
        let registry = PlaceholderRegistry()
        let url = root.appendingPathComponent("a.jpg")
        XCTAssertEqual(registry.create(at: url), 0)
        let handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Data("data".utf8))
        try handle.close()
        registry.removeAll()
        XCTAssertEqual(try Data(contentsOf: url), Data("data".utf8))
    }

    func testRegistryRefusesATakenName() throws {
        let registry = PlaceholderRegistry()
        let url = try write("keep", to: root.appendingPathComponent("a.jpg"))
        XCTAssertEqual(registry.create(at: url), EEXIST)
        XCTAssertEqual(registry.count, 0)
        registry.removeAll()
        XCTAssertEqual(try Data(contentsOf: url), Data("keep".utf8))
    }

    /// A failed rename removes only its own placeholder, not a file that took the name meanwhile.
    func testFailedRenameKeepsAFileThatReplacedThePlaceholder() throws {
        let destination = root.appendingPathComponent("out/photo.jpg")
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        XCTAssertThrowsError(try FileCommitter.renameOverPlaceholder(
            root.appendingPathComponent("missing"), to: destination, beforeRename: {
                try? FileManager.default.removeItem(at: destination)
                try? Data("someone else".utf8).write(to: destination)
            }))
        XCTAssertEqual(try Data(contentsOf: destination), Data("someone else".utf8))
        XCTAssertEqual(FileCommitter.pendingPlaceholderCount, 0)
    }
}
