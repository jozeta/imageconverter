import Foundation

/// Moves a file to the Trash. Injected so tests never touch the real Trash.
public typealias Trasher = @Sendable (URL) throws -> Void

/// Moves a file to the user's Trash.
public let systemTrash: Trasher = { url in
    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
}

public enum FileCommitter {
    /// Prefix of the hidden temporary files written next to the destination.
    public static let tempPrefix = ".imageconverter-"

    /// Writes `data` next to its destination as a temporary file, then moves it into place, so a
    /// half-written file never appears under the final name. An existing file is only replaced
    /// when `plan.replacesSource` is set (in place, keeping its path). Otherwise the move is exclusive
    /// (`renamex_np` with `RENAME_EXCL`): when something already has the planned name (another run, another app),
    /// the file takes the next free `_n` (`plan.naming`, claimed in `PlannedDestinations`), up to
    /// `maxCommitAttempts` names. Returns the URL actually written.
    /// The original is trashed only after the new file is in place. If trashing fails, the new
    /// file stays and `.writeFailed("Converted, but couldn't move the original to the Trash: …")`
    /// is thrown. Every other failure removes the temp file and throws `.writeFailed`; when a failed in-place
    /// replace left the original elsewhere, it is moved back first (`recoverOriginal`), or the reason says where it is.
    @discardableResult
    public static func commit(_ data: Data, for plan: PlannedOutput, trash: Trasher = systemTrash,
                              replaceItem: ReplaceItem = systemReplaceItem) throws -> URL {
        guard !(plan.replacesSource && plan.trashesSource) else {
            throw ConversionError.writeFailed("Invalid output plan")
        }
        let files = FileManager.default
        let directory = plan.destination.deletingLastPathComponent()
        let temp = beginTemp(in: directory)
        defer { endTemp(temp) }

        let written: URL
        var keepTemp = false
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: temp, options: [.withoutOverwriting])
            if plan.replacesSource {
                do {
                    try replaceItem(plan.destination, temp)
                } catch {
                    guard let note = recoverOriginal(after: error, at: plan.destination) else { throw error }
                    keepTemp = strandedOriginal(in: error)?.standardizedFileURL.path == temp.standardizedFileURL.path
                    throw ConversionError.writeFailed(error.localizedDescription + " " + note)
                }
                written = plan.destination
            } else {
                written = try placeExclusively(temp, at: plan.destination,
                                               naming: plan.naming ?? OutputNaming(destination: plan.destination))
            }
        } catch {
            if !keepTemp { try? files.removeItem(at: temp) }
            if let error = error as? ConversionError { throw error }
            throw ConversionError.writeFailed(error.localizedDescription)
        }

        if plan.trashesSource {
            do {
                try trash(plan.item.source)
            } catch {
                throw ConversionError.writeFailed(trashFailurePrefix + error.localizedDescription)
            }
        }
        return written
    }

    /// How many other names (`_2`, `_3`, …) a commit tries when its planned name is taken.
    static let maxCommitAttempts = 1000

    /// Moves `temp` to `destination`, or to the next free name of `naming` in its folder when something is
    /// already there; never replaces anything.
    private static func placeExclusively(_ temp: URL, at destination: URL, naming: OutputNaming) throws -> URL {
        if try renameExclusive(temp, to: destination) { return destination }
        let directory = destination.deletingLastPathComponent()
        var tried = 0
        for number in 2...Int.max {
            guard tried < maxCommitAttempts else { break }
            let candidate = directory.appendingPathComponent(naming.fileName(number))
            guard FileIdentity.pathKey(candidate) != FileIdentity.pathKey(destination) else { continue }
            tried += 1
            guard !FileManager.default.fileExists(atPath: candidate.path),
                  let key = PlannedDestinations.claimKey(candidate) else { continue }
            defer { PlannedDestinations.releaseKey(key) }
            if try renameExclusive(temp, to: candidate) { return candidate }
        }
        throw ConversionError.writeFailed(OutputPlanner.noFreeNameReason)
    }

    /// The exclusive rename: 0, or the `errno` it failed with (-1: a path with no file system representation).
    typealias ExclusiveRename = (URL, URL) -> Int32

    /// `renamex_np` with `RENAME_EXCL`; errno is read right after the call, before anything else can change it.
    static let systemExclusiveRename: ExclusiveRename = { source, destination in
        source.withUnsafeFileSystemRepresentation { origin in
            destination.withUnsafeFileSystemRepresentation { target -> Int32 in
                guard let origin, let target else { return -1 }
                return renamex_np(origin, target, UInt32(RENAME_EXCL)) == 0 ? 0 : errno
            }
        }
    }

    /// Renames `source` to `destination` only when nothing has that name (atomic, `RENAME_EXCL`); false when
    /// something does, throws for every other failure. Volumes without `RENAME_EXCL` (exFAT, some network volumes:
    /// `ENOTSUP`/`EINVAL`) reserve the name instead (`renameOverPlaceholder`).
    static func renameExclusive(_ source: URL, to destination: URL,
                                exclusiveRename: ExclusiveRename = systemExclusiveRename) throws -> Bool {
        switch exclusiveRename(source, destination) {
        case 0: return true
        case EEXIST: return false
        case ENOTSUP, EINVAL: return try renameOverPlaceholder(source, to: destination)
        case -1: throw ConversionError.writeFailed("Invalid file name")
        case let code: throw posixFailure(code)
        }
    }

    /// Reserves `destination` by creating it exclusively (`O_CREAT | O_EXCL`: false when it exists), then renames
    /// `source` over that empty placeholder of its own; the placeholder is removed when the rename fails. Until the
    /// rename, the placeholder is in `placeholders`, so a forced exit removes it (`removeOwnPlaceholders`).
    /// `beforeRename` runs between the two steps (tests).
    static func renameOverPlaceholder(_ source: URL, to destination: URL,
                                      beforeRename: () -> Void = {}) throws -> Bool {
        switch placeholders.create(at: destination) {
        case 0: break
        case EEXIST: return false
        case -1: throw ConversionError.writeFailed("Invalid file name")
        case let code: throw posixFailure(code)
        }
        beforeRename()
        let renamed = placeholders.finish(destination) {
            source.withUnsafeFileSystemRepresentation { origin in
                destination.withUnsafeFileSystemRepresentation { target -> Int32 in
                    guard let origin, let target else { return -1 }
                    return rename(origin, target) == 0 ? 0 : errno
                }
            }
        }
        guard renamed == 0 else {
            throw renamed == -1 ? ConversionError.writeFailed("Invalid file name") : posixFailure(renamed)
        }
        return true
    }

    private static func posixFailure(_ code: Int32) -> ConversionError {
        .writeFailed(POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO).localizedDescription)
    }

    /// Starts the reason of a failure that happened after the new file was in place.
    static let trashFailurePrefix = "Converted, but couldn't move the original to the Trash: "

    // MARK: Temp files

    /// Temp files this process is writing right now, and every folder it has written to; a clean-up never
    /// removes a temp file that is still being written here.
    private static let state = TempState()

    /// A new temp file URL in `directory`, registered as in use until `endTemp`.
    static func beginTemp(in directory: URL) -> URL {
        let temp = directory.appendingPathComponent("\(tempPrefix)\(UUID().uuidString)\(tempSuffix)")
        state.begin(temp)
        return temp
    }

    static func endTemp(_ temp: URL) { state.end(temp) }

    static let tempSuffix = ".tmp"

    /// Temp files younger than this survive the clean-up after a cancel (they may belong to another process).
    public static let cancelCleanupAge: TimeInterval = 60

    /// True only for the exact pattern `.imageconverter-<UUID>.tmp`, with an uppercase UUID as
    /// `UUID().uuidString` writes it.
    public static func isTempFileName(_ name: String) -> Bool {
        guard name.hasPrefix(tempPrefix), name.hasSuffix(tempSuffix) else { return false }
        let middle = String(name.dropFirst(tempPrefix.count).dropLast(tempSuffix.count))
        return UUID(uuidString: middle)?.uuidString == middle
    }

    /// Every folder a commit has written to in this process (standardized), for the clean-up when the app quits.
    public static var writtenDirectories: [URL] { state.directories }

    /// Removes this app's temp files directly in `directories` (not in subfolders): only regular files (never
    /// folders or links) named exactly `.imageconverter-<UUID>.tmp`, older than `age` seconds, and not being
    /// written by this process right now. Called when a run is cancelled, when the app quits and, with an age
    /// of an hour, at the start of a run. The files are deleted, not "securely wiped": on SSDs and APFS
    /// (copy-on-write) overwriting a file doesn't reliably overwrite its old blocks, so wiping would promise
    /// something it can't do.
    public static func cleanUp(in directories: [URL], olderThan age: TimeInterval = 0, now: Date = Date()) {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        for folder in directories {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { continue }
            for name in names where isTempFileName(name) {
                let url = folder.appendingPathComponent(name)
                guard !state.isInUse(url), let values = try? url.resourceValues(forKeys: keys),
                      values.isRegularFile == true, values.isSymbolicLink != true,
                      let modified = values.contentModificationDate,
                      age <= 0 || now.timeIntervalSince(modified) >= age else {
                    continue
                }
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Removes the temp files this process is writing right now (and only those: a temp file made by the app, a job
    /// or another command-line run in the same folder is never touched). For the forced exit of the command line.
    public static func removeOwnTemps() {
        for path in state.inUsePaths { try? FileManager.default.removeItem(atPath: path) }
    }
}

/// Lock-protected bookkeeping for `FileCommitter`'s temp files.
private final class TempState: @unchecked Sendable {
    private let lock = NSLock()
    private var inUse = Set<String>()
    private var folders: [URL] = []
    private var folderPaths = Set<String>()

    func begin(_ temp: URL) {
        let folder = temp.deletingLastPathComponent().standardizedFileURL
        lock.lock()
        inUse.insert(temp.standardizedFileURL.path)
        if folderPaths.insert(folder.path).inserted { folders.append(folder) }
        lock.unlock()
    }

    func end(_ temp: URL) {
        lock.lock()
        inUse.remove(temp.standardizedFileURL.path)
        lock.unlock()
    }

    func isInUse(_ url: URL) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return inUse.contains(url.standardizedFileURL.path)
    }

    var inUsePaths: [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(inUse)
    }

    var directories: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return folders
    }
}
