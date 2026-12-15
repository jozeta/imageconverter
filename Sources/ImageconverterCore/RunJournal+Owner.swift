import Foundation

extension RunJournal {
    /// The journal of a batch that was interrupted: `pending`, unless a running batch owns it (`isInUse`), in this
    /// or another instance of the app (the old version still finishing while the updated one starts). What the app
    /// offers to resume at launch.
    public static func interrupted(at url: URL? = defaultURL) -> RunJournal? {
        guard let url, !isInUse(at: url) else { return nil }
        return pending(at: url)
    }

    /// Whether a running batch holds the journal at `url` (`RunJournalOwner`; the lock goes with its process, so a
    /// crash leaves the journal unowned).
    public static func isInUse(at url: URL) -> Bool {
        RunJournalOwner.isHeld(for: url)
    }
}

/// The running batch's claim on its journal: an exclusive `flock` on `journal.json.lock` next to it, held for as
/// long as the run goes. The kernel drops it when the process ends, so a journal left by a crash or a forced quit
/// is unowned and offered for resuming, while one that a running instance is still writing never is. The lock
/// file itself stays (removing it would let two processes lock different files).
final class RunJournalOwner: @unchecked Sendable {
    private let lock = NSLock()
    private var descriptor: Int32

    /// Nil when another running batch owns the journal (or the lock file can't be opened).
    init?(for journal: URL) {
        let url = Self.lockURL(for: journal)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { return nil }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        self.descriptor = descriptor
    }

    deinit { release() }

    func release() {
        lock.lock()
        defer { lock.unlock() }
        guard descriptor >= 0 else { return }
        flock(descriptor, LOCK_UN)
        close(descriptor)
        descriptor = -1
    }

    static func lockURL(for journal: URL) -> URL {
        journal.deletingLastPathComponent().appendingPathComponent(journal.lastPathComponent + ".lock")
    }

    /// Whether a running batch (in any process) holds the journal's lock. Asks with a shared lock, given back at once.
    static func isHeld(for journal: URL) -> Bool {
        let descriptor = open(lockURL(for: journal).path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_SH | LOCK_NB) == 0 else { return errno == EWOULDBLOCK }
        flock(descriptor, LOCK_UN)
        return false
    }
}
