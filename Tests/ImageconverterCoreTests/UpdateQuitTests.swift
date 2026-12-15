@testable import ImageconverterCore
import XCTest

/// Updating and quitting: the relaunch's quit (A1), no new work while an update installs (A2), the quit's bounded
/// wait for saving runs, and a running batch's journal never offered for resuming in another instance (A2).
final class UpdateQuitTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws { root = try TestImages.tempDir().resolvingSymlinksInPath() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private var journalURL: URL { root.appendingPathComponent("support/imageconverter/journal.json") }

    private func journal(_ count: Int = 3) -> RunJournal {
        let items = (0..<count).map { InputItem(source: URL(fileURLWithPath: "/tmp/\($0).png"), relativeDirectory: "") }
        return RunJournal(items: items, pipeline: Pipeline(), mode: .overwrite)
    }

    // MARK: Holding new work while an update installs

    @MainActor
    func testNewWorkHeldFromTheInstallUntilItFails() async {
        let activity = InstallActivity()
        XCTAssertNil(activity.newWorkRefusal)
        await activity.perform {
            XCTAssertEqual(activity.newWorkRefusal, InstallActivity.holdMessage, "held during the service call")
        }
        XCTAssertNotNil(activity.newWorkRefusal, "still held after a successful install: the app relaunches next")
        activity.releaseNewWork()
        XCTAssertNil(activity.newWorkRefusal)

        struct Refused: Error {}
        do { try await activity.perform { throw Refused() } } catch {}
        XCTAssertNil(activity.newWorkRefusal, "a failed install lets work start again")

        activity.holdNewWork()
        XCTAssertNotNil(activity.newWorkRefusal, "the relaunch holds it too")
        XCTAssertEqual(AutomationError.updating.message, InstallActivity.holdMessage)
    }

    /// Ending the hold tells the app once (it re-arms the job watchers the hold switched off), also when the
    /// install fails; releasing when nothing was held says nothing.
    @MainActor
    func testEndingTheHoldIsAnnouncedOnce() async {
        struct Failure: Error {}
        let activity = InstallActivity()
        var released = 0
        activity.onRelease = { released += 1 }

        activity.releaseNewWork()
        XCTAssertEqual(released, 0)
        activity.holdNewWork()
        activity.releaseNewWork()
        activity.releaseNewWork()
        XCTAssertEqual(released, 1)
        _ = try? await activity.perform { throw Failure() }
        XCTAssertEqual(released, 2)
        _ = await activity.perform { 1 }
        XCTAssertEqual(released, 2)
    }

    func testRelaunchRefusedWhileAnythingRuns() {
        XCTAssertEqual(UpdateInstallPlan.canRelaunch(isRunning: false), .allowed)
        XCTAssertEqual(UpdateInstallPlan.canRelaunch(isRunning: true),
                       .refused("Finish the running batch, job or Shortcuts action first, then choose Relaunch."))
    }

    // MARK: The relaunch's quit

    func testRelaunchReportsARefusalOnlyWhenTheQuitDidNotGoAhead() {
        XCTAssertTrue(QuitPolicy.quitWasRefused(answer: nil), "AppKit refused without asking (a sheet)")
        XCTAssertTrue(QuitPolicy.quitWasRefused(answer: .cancel), "the user kept the app running")
        XCTAssertFalse(QuitPolicy.quitWasRefused(answer: .later), "stopping runs, quits when they ended")
        XCTAssertFalse(QuitPolicy.quitWasRefused(answer: .now))
    }

    func testQuitWaitIsBoundedButLongerForSaving() {
        XCTAssertFalse(QuitWait.keepWaiting(elapsed: 0, running: false, saving: false), "nothing left: quit")
        XCTAssertTrue(QuitWait.keepWaiting(elapsed: 5, running: true, saving: false))
        XCTAssertFalse(QuitWait.keepWaiting(elapsed: QuitWait.runLimit, running: true, saving: false),
                       "a run stuck in one image doesn't keep the app")
        XCTAssertTrue(QuitWait.keepWaiting(elapsed: QuitWait.runLimit + 5, running: true, saving: true),
                      "files, ledgers and history being saved do")
        XCTAssertFalse(QuitWait.keepWaiting(elapsed: QuitWait.saveLimit, running: false, saving: true), "but bounded")
        XCTAssertGreaterThan(QuitWait.saveLimit, QuitWait.runLimit)
    }

    // MARK: The journal's owner

    func testRunningBatchsJournalIsNotOfferedOrDiscarded() throws {
        let writer = RunJournalWriter(url: journalURL, journal: journal())
        writer.writeNow()
        writer.markCompleted(1)
        writer.waitForWrites()
        XCTAssertTrue(RunJournal.isInUse(at: journalURL))
        XCTAssertNil(RunJournal.interrupted(at: journalURL), "a batch that is still running isn't interrupted")
        RunJournal.discard(at: journalURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: journalURL.path), "another instance can't delete it")

        // The process ended without finishing (a crash): the lock goes with it and the batch is offered.
        writer.abandonForTesting()
        XCTAssertFalse(RunJournal.isInUse(at: journalURL))
        XCTAssertEqual(RunJournal.interrupted(at: journalURL)?.completed, [1])
        RunJournal.discard(at: journalURL)
        XCTAssertNil(RunJournal.interrupted(at: journalURL))
    }

    func testSecondRunLeavesTheOwnersJournalAlone() throws {
        let first = RunJournalWriter(url: journalURL, journal: journal(3))
        first.writeNow()
        first.markCompleted(0)
        first.waitForWrites()
        let second = RunJournalWriter(url: journalURL, journal: journal(5))
        second.writeNow()
        second.markCompleted(4)
        second.waitForWrites()
        second.remove()
        XCTAssertEqual(RunJournal.pending(at: journalURL)?.items.count, 3, "the owner's journal is untouched")
        XCTAssertEqual(RunJournal.pending(at: journalURL)?.completed, [0])
        first.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: journalURL.path))
        XCTAssertFalse(RunJournal.isInUse(at: journalURL), "released when the run ends")
    }
}
