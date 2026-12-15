import Foundation

/// The per-item log of a job run, `jobs/<id>.ledger.log`: one JSON line per item the run finished (the source's
/// version before the run and the files written for it), appended as each item is committed. The ledger itself is
/// saved once, at the end of the run; when the run never gets there (a crash, a forced quit, a second Ctrl-C), the
/// log still says what it did, so the next run doesn't process those files again (in overwrite mode: resize or
/// watermark a replaced original twice) or take their outputs as inputs. Every ledger read applies the log after
/// the saved ledger, and every ledger write (which saves what was read) removes it.
extension JobStore {
    /// One finished item.
    struct LedgerLogLine: Codable, Equatable {
        var processed: FileFingerprint
        var outputs: [FileFingerprint]

        var isValid: Bool {
            ([processed] + outputs).allSatisfy {
                $0.path.hasPrefix("/") && $0.size >= 0 && $0.modified.isFinite
            }
        }
    }

    public func ledgerLogURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).ledger.log", isDirectory: false)
    }

    /// Appends one finished item: `processed` is the source as it was before the run, `outputs` the files written
    /// for it. One `write` of a whole line to a file opened for appending, so a crash leaves at most a torn last
    /// line, which reading ignores.
    public func logCompletedItem(id: UUID, processed: FileFingerprint, outputs: [FileFingerprint]) throws {
        var data = try JSONEncoder().encode(LedgerLogLine(processed: processed, outputs: outputs))
        data.append(UInt8(ascii: "\n"))
        ledgerLock.lock()
        defer { ledgerLock.unlock() }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let descriptor = open(ledgerLogURL(for: id).path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw CocoaError(.fileWriteUnknown)
        }
        let written = data.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
        guard written == data.count else { throw CocoaError(.fileWriteUnknown) }
    }

    /// Applies the log's complete lines in order. A complete line that isn't a valid item makes the ledger
    /// untrusted (like a damaged ledger file: reset it); an unfinished last line is what a crash mid-append leaves.
    /// Caller holds `ledgerLock`.
    func applyLog(to ledger: inout ProcessedLedger, id: UUID) throws {
        let url = ledgerLogURL(for: id)
        var info = stat()
        if lstat(url.path, &info) != 0, errno == ENOENT { return }
        let data = try StoredFile.readData(url, maxSize: Self.maxLedgerFileSize)
        var lines = data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        // After the last newline: empty, or a line the crash cut short.
        lines.removeLast()
        let decoder = JSONDecoder()
        for line in lines where !line.isEmpty {
            guard let item = try? decoder.decode(LedgerLogLine.self, from: Data(line)), item.isValid else {
                throw PresetError.invalidStructure
            }
            ledger.recordProcessed([item.processed])
            ledger.recordOutputs(item.outputs)
        }
    }

    /// Caller holds `ledgerLock`.
    func removeLog(id: UUID) throws {
        do {
            try FileManager.default.removeItem(at: ledgerLogURL(for: id))
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileNoSuchFileError {
            return
        }
    }
}
