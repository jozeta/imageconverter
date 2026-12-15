import Foundation

extension FileCommitter {
    // MARK: Failed in-place replace

    /// Replaces `original` with `newItem` in place: (original, new item).
    public typealias ReplaceItem = (URL, URL) throws -> Void

    /// `FileManager.replaceItemAt`, which keeps the original's creation date, permissions and Finder labels.
    public static let systemReplaceItem: ReplaceItem = { original, newItem in
        _ = try FileManager.default.replaceItemAt(original, withItemAt: newItem)
    }

    /// The `userInfo` key `replaceItemAt` sets when, after a failure, the original is neither where it was nor in
    /// a temporary location; its value is an `NSURL` naming where the original is.
    static let originalItemLocationKey = "NSFileOriginalItemLocationKey"

    /// Where a failed replace left the original, from the error or its underlying errors; nil when it didn't say.
    static func strandedOriginal(in error: Error) -> URL? {
        var current: NSError? = error as NSError
        var depth = 0
        while let nsError = current, depth < 8 {
            switch nsError.userInfo[originalItemLocationKey] {
            case let url as URL: return url
            case let url as NSURL: return url as URL
            case let path as String: return URL(fileURLWithPath: path)
            default: break
            }
            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }
        return nil
    }

    /// After a failed in-place replace: when the error says the original was left elsewhere and nothing has its
    /// name, moves it back (never replacing anything, never deleting it). Returns nil when there was nothing to do
    /// or it is back; otherwise a sentence for the report saying where the original is.
    static func recoverOriginal(after error: Error, at destination: URL) -> String? {
        guard let stranded = strandedOriginal(in: error) else { return nil }
        guard stranded.standardizedFileURL.path != destination.standardizedFileURL.path else { return nil }
        var info = stat()
        let occupied = destination.withUnsafeFileSystemRepresentation { path -> Bool in
            guard let path else { return true }
            return lstat(path, &info) == 0 || errno != ENOENT
        }
        if !occupied {
            // moveItem never replaces: it fails when something took the name meanwhile.
            if (try? FileManager.default.moveItem(at: stranded, to: destination)) != nil { return nil }
        }
        // Under a temp name the original would be deleted by the next temp clean-up: give it a kept name.
        let location = isTempFileName(stranded.lastPathComponent)
            ? keptName(for: stranded, beside: destination) ?? stranded : stranded
        return "The original is now at \(location.path)."
    }

    /// Moves the original stranded at `stranded` to `<name> (original).<ext>` (then `(original 2)`, …) next to
    /// `destination`, never replacing anything. Nil when no name could be taken.
    static func keptName(for stranded: URL, beside destination: URL) -> URL? {
        let folder = destination.deletingLastPathComponent()
        let base = destination.deletingPathExtension().lastPathComponent
        let ext = destination.pathExtension
        for number in 1...20 {
            let label = number == 1 ? "original" : "original \(number)"
            var target = folder.appendingPathComponent("\(base) (\(label))")
            if !ext.isEmpty { target.appendPathExtension(ext) }
            let result = stranded.withUnsafeFileSystemRepresentation { from in
                target.withUnsafeFileSystemRepresentation { into -> Int32 in
                    guard let from, let into else { return EINVAL }
                    return renamex_np(from, into, UInt32(RENAME_EXCL)) == 0 ? 0 : errno
                }
            }
            if result == 0 { return target }
            if result == EEXIST { continue }
            // No exclusive rename on this volume: moveItem refuses a taken name too.
            if (try? FileManager.default.moveItem(at: stranded, to: target)) != nil { return target }
            if !FileManager.default.fileExists(atPath: target.path) { return nil }
        }
        return nil
    }

    // MARK: Name placeholders

    /// Placeholders this process created on volumes without `RENAME_EXCL` and hasn't renamed over yet.
    static let placeholders = PlaceholderRegistry()

    /// How many placeholders are waiting for their rename (for tests).
    static var pendingPlaceholderCount: Int { placeholders.count }

    /// Removes the empty name placeholders this process created and hasn't renamed a file over yet (only while
    /// each is still the same, empty file). For the forced exit of the command line, with `removeOwnTemps`.
    public static func removeOwnPlaceholders() { placeholders.removeAll() }
}

/// The name placeholders a commit creates on volumes without `RENAME_EXCL` (exFAT, some network volumes). Creating
/// one, renaming over it and removing it all happen under one lock, so a forced exit's clean-up can't remove a file
/// that was just renamed into place.
final class PlaceholderRegistry: @unchecked Sendable {
    private struct Entry {
        let device: dev_t
        let inode: ino_t
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }

    /// Creates an empty file at `url` exclusively and remembers it: 0, the `errno` (`EEXIST` when the name is
    /// taken), or -1 for a path with no file system representation.
    func create(at url: URL) -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        return url.withUnsafeFileSystemRepresentation { target -> Int32 in
            guard let target else { return -1 }
            let descriptor = open(target, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW, 0o600)
            guard descriptor >= 0 else { return errno }
            defer { close(descriptor) }
            var info = stat()
            if fstat(descriptor, &info) == 0 {
                entries[url.path] = Entry(device: info.st_dev, inode: info.st_ino)
            }
            return 0
        }
    }

    /// Runs `rename` (0 or an `errno`) and forgets the placeholder at `url`; when the rename failed, the placeholder
    /// is removed if it is still the same empty file.
    func finish(_ url: URL, rename: () -> Int32) -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        let result = rename()
        if result != 0, let entry = entries[url.path] { Self.removeIfUnchanged(url.path, entry) }
        entries[url.path] = nil
        return result
    }

    /// Removes every remembered placeholder that is still the same empty regular file, and forgets them all.
    /// Waits at most `timeout` for a commit in progress (a hung network rename must not keep a forced exit waiting).
    func removeAll(timeout: TimeInterval = 2) {
        guard lock.lock(before: Date(timeIntervalSinceNow: timeout)) else { return }
        defer { lock.unlock() }
        for (path, entry) in entries { Self.removeIfUnchanged(path, entry) }
        entries.removeAll()
    }

    private static func removeIfUnchanged(_ path: String, _ entry: Entry) {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size == 0,
              info.st_dev == entry.device, info.st_ino == entry.inode else { return }
        unlink(path)
    }
}
