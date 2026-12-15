import AppKit
import ImageconverterCore

/// Decides whether the app may quit now (`applicationShouldTerminate`), with Core `QuitPolicy`. While the update
/// installer service is replacing the app it only offers to wait. With a manual batch, a job run or a Shortcuts
/// action going (or waiting for its turn) it asks "Stop and quit?" first; on yes it cancels everything, waits
/// (Core `QuitWait`: up to 10 s for runs to stop, up to a minute while what they finished is still being saved)
/// until runs have committed their files and saved their ledgers and history, removes the app's leftover temp
/// files, forgets the manual run's journal (only when a manual batch was running; the user chose to stop, a crash
/// still leaves it for the next launch), and then lets the app quit.
///
/// Quits start here too (`requestQuit`: ⌘Q, the menu bar's Quit, the Dock's Quit, logout and shutdown; `quit`:
/// the update's relaunch), so update sheets that would block them are put away first and a quit the app starts
/// itself begins in a fresh run-loop turn.
@MainActor
final class QuitCoordinator {
    static let shared = QuitCoordinator()
    /// Set once "Stop and Quit" was chosen; the quit then always completes (`finishQuitting` answers yes), so it is
    /// never reset. A cancelled question never sets it.
    private var isStopping = false
    /// The last answer `shouldTerminate` gave, cleared before a quit the app starts: nil afterwards means AppKit
    /// refused without asking (a sheet still attached).
    private var lastAnswer: QuitAnswer?
    /// "Stop and Quit" was already chosen in `requestQuit` (asked before the update sheets were put away, so a
    /// cancelled quit leaves an offer and its download alone); `shouldTerminate` doesn't ask again.
    private var confirmedAhead = false

    private var model: AppModel? { ExternalActions.shared.model }
    private var jobs: JobsController { JobsController.shared }

    private var manualRunning: Bool { model?.isRunning ?? false }
    private var actions: AutomationRuns { AutomationRuns.shared }
    private var work: RunningWork {
        RunningWork(manualBatch: manualRunning, jobs: jobs.hasActiveRuns ? max(jobs.runningCount, 1) : 0,
                    actions: actions.count, installingUpdate: UpdateController.shared.installActivity.isInstalling)
    }
    private var anythingRunning: Bool { work.anything }
    /// What finished runs are still writing: job ledgers' history and error log, a manual run's or an action's
    /// History entry.
    private var saving: Bool {
        jobs.hasPendingWrites || (model?.pendingHistoryWrites ?? 0) > 0 || actions.pendingHistoryWrites > 0
    }

    func shouldTerminate() -> NSApplication.TerminateReply {
        let answer = decide()
        lastAnswer = answer
        switch answer {
        case .now: return .terminateNow
        case .later: return .terminateLater
        case .cancel: return .terminateCancel
        }
    }

    private func decide() -> QuitAnswer {
        if isStopping { return .later }
        guard let question = QuitPolicy.question(for: work) else { return .now }
        guard confirmedAhead || confirm(question) else { return .cancel }
        isStopping = true
        // Only a manual batch's journal is forgotten; a job-only quit keeps any pending resume offer.
        let manual = manualRunning
        stopEverything()
        Task { await finishQuitting(clearJournal: manual) }
        return .later
    }

    /// ⌘Q, the menu bar's Quit, the Dock's Quit, logout and shutdown. AppKit refuses to quit, without asking the
    /// delegate, while a window has a sheet attached, so update sheets that came up by themselves (the first-launch
    /// question, a release the launch check found) would block a logout: they are put away first and the quit goes
    /// on as usual (it asks when something runs). While the installer service works, the "wait" question is shown
    /// instead (the offer sheet shows the progress). Other sheets (an editor with changes) stay, and AppKit keeps
    /// the app open as before. Returns false when the app isn't quitting.
    @discardableResult
    func requestQuit() -> Bool {
        // Another sheet keeps the app open anyway: the update sheets stay as they are then.
        if !otherSheetAttached {
            // Asked first (while installing: only "Wait"), so a cancelled quit changes nothing.
            if let question = QuitPolicy.question(for: work) {
                guard confirm(question) else { return false }
                confirmedAhead = true
            }
            defer { confirmedAhead = false }
            guard UpdateController.shared.putAwayForQuit() else { return false }
            endUpdateSheets()
            return terminate()
        }
        return terminate()
    }

    private func terminate() -> Bool {
        lastAnswer = nil
        NSApp.terminate(nil)
        return !QuitPolicy.quitWasRefused(answer: lastAnswer)
    }

    /// `requestQuit` from a fresh run-loop turn (menu items).
    func requestQuitSoon() {
        onFreshTurn { self.requestQuit() }
    }

    /// Quits for the update's relaunch, in a fresh run-loop turn: called from a main-actor task (a main-queue job),
    /// a quit that has to wait for runs would never get its answer (AppKit's wait for the reply doesn't run main-queue
    /// work). `onRefused` runs only when the quit really didn't go ahead (`QuitPolicy.quitWasRefused`).
    func quit(onRefused: @escaping @MainActor () -> Void) {
        onFreshTurn {
            self.lastAnswer = nil
            NSApp.terminate(nil)
            // Back here when the app isn't quitting (now exits; later quits once the runs have stopped).
            if QuitPolicy.quitWasRefused(answer: self.lastAnswer) { onRefused() }
        }
    }

    /// Runs `body` from a run-loop timer in the default mode (after any modal session), not from the main queue.
    private func onFreshTurn(_ body: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: 0, repeats: false) { _ in
            MainActor.assumeIsolated { body() }
        }
        RunLoop.main.add(timer, forMode: .default)
    }

    private var otherSheetAttached: Bool {
        NSApp.windows.contains { window in
            window.attachedSheet.map { $0.identifier != UpdateSheetWindow.identifier } ?? false
        }
    }

    /// Ends the update sheets (tagged `UpdateSheetWindow.identifier`); others stay.
    private func endUpdateSheets() {
        for window in NSApp.windows {
            if let sheet = window.attachedSheet, sheet.identifier == UpdateSheetWindow.identifier {
                window.endSheet(sheet)
            }
        }
    }

    /// "Stop and quit?" Cancel is the default (Return) and also answers Escape. While an update installs there is
    /// only Wait: the answer is always no.
    private func confirm(_ question: QuitQuestion) -> Bool {
        let alert = NSAlert()
        alert.messageText = question.title
        alert.informativeText = question.message
        alert.alertStyle = .warning
        let stop = question.stopButton.map { alert.addButton(withTitle: $0) }
        stop?.keyEquivalent = ""
        let cancel = alert.addButton(withTitle: question.cancelButton)
        cancel.keyEquivalent = "\u{1b}"
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        let answer = alert.runModal()
        return stop != nil && answer == .alertFirstButtonReturn
    }

    private func stopEverything() {
        jobs.stopForQuit()
        model?.cancel()
        actions.cancelAll()
    }

    private func finishQuitting(clearJournal: Bool) async {
        let start = Date()
        // Runs end after committing their files and saving their ledgers; then their history is written.
        while QuitWait.keepWaiting(elapsed: Date().timeIntervalSince(start),
                                   running: anythingRunning || actions.isActive, saving: saving) {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let directories = FileCommitter.writtenDirectories
        // A minute's grace like the cancel path: a temp file the command-line tool is writing into the same folder
        // right now isn't this app's to remove.
        await Task.detached(priority: .userInitiated) {
            FileCommitter.cleanUp(in: directories, olderThan: FileCommitter.cancelCleanupAge)
        }.value
        if clearJournal { RunJournal.discard(at: AppDefaults.journalURL) }
        NSApp.reply(toApplicationShouldTerminate: true)
    }
}
