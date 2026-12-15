import Foundation

/// What is going on when the user quits: a manual batch, job runs, Shortcuts actions (running or waiting for their
/// turn), and an update install (from the installer service call's start until it returns).
public struct RunningWork: Equatable, Sendable {
    public var manualBatch: Bool
    public var jobs: Int
    public var actions: Int
    public var installingUpdate: Bool

    public init(manualBatch: Bool = false, jobs: Int = 0, actions: Int = 0, installingUpdate: Bool = false) {
        self.manualBatch = manualBatch
        self.jobs = jobs
        self.actions = actions
        self.installingUpdate = installingUpdate
    }

    public var anything: Bool { manualBatch || jobs > 0 || actions > 0 || installingUpdate }
}

/// The question the app asks before quitting.
public struct QuitQuestion: Equatable, Sendable {
    public let title: String
    public let message: String
    /// The button that stops everything and quits; nil while an update is installing (D1): the installer service
    /// is replacing the app then, so only waiting is offered.
    public let stopButton: String?
    /// Keeps the app running (the default button; also Escape).
    public let cancelButton: String
}

public enum QuitPolicy {
    /// nil: nothing is running, the app quits at once.
    public static func question(for work: RunningWork) -> QuitQuestion? {
        guard work.anything else { return nil }
        if work.installingUpdate {
            return QuitQuestion(
                title: "An update is being installed",
                message: "imageconverter is replacing itself with the new version. Quitting now could leave no app "
                    + "in its place. When the update is in place imageconverter opens again by itself (or says what "
                    + "went wrong); quit after that.",
                stopButton: nil, cancelButton: "Wait")
        }
        return QuitQuestion(title: "Stop and quit?",
                            message: message(manual: work.manualBatch, jobs: work.jobs, actions: work.actions),
                            stopButton: "Stop and Quit", cancelButton: "Cancel")
    }

    static func message(manual: Bool, jobs: Int, actions: Int) -> String {
        var running: [String] = []
        if manual { running.append("a batch") }
        if jobs > 0 { running.append(jobs == 1 ? "a job" : "\(jobs) jobs") }
        if actions > 0 { running.append(actions == 1 ? "a Shortcuts action" : "\(actions) Shortcuts actions") }
        let list = running.count > 2 ? running.dropLast().joined(separator: ", ") + " and " + (running.last ?? "")
            : running.joined(separator: " and ")
        return "imageconverter is converting \(list). Files already written are kept; "
            + "the rest is not converted. Nothing half-written is left behind."
    }

    /// Whether a quit the app started itself (the update's relaunch) didn't go ahead: AppKit refused without asking
    /// the delegate (nil, e.g. a sheet still attached) or the delegate cancelled it. `.later` is not a refusal:
    /// the runs are being stopped and the app quits when they have ended.
    public static func quitWasRefused(answer: QuitAnswer?) -> Bool {
        switch answer {
        case nil, .cancel?: true
        case .now?, .later?: false
        }
    }
}

/// The app delegate's answer to a quit (`NSApplication.TerminateReply` without AppKit).
public enum QuitAnswer: Equatable, Sendable {
    case now, later, cancel
}

/// How long a confirmed quit waits for the runs it stopped. Runs stop between files; a run still busy after
/// `runLimit` (one huge image, a model download) doesn't keep the app, but saving what finished (files being
/// committed, job ledgers, History, the error log) does, up to `saveLimit`, so a quit never loses the record of
/// files already written.
public enum QuitWait {
    public static let runLimit: TimeInterval = 10
    public static let saveLimit: TimeInterval = 60

    /// `running`: a batch, job run or Shortcuts action hasn't ended; `saving`: something it finished is still being
    /// written.
    public static func keepWaiting(elapsed: TimeInterval, running: Bool, saving: Bool) -> Bool {
        if saving { return elapsed < saveLimit }
        return running && elapsed < runLimit
    }
}

/// Whether the update installer service is working right now: set for exactly as long as `perform`'s body (the
/// one XPC call) runs, also when it throws. Quitting asks while it is set (`RunningWork.installingUpdate`).
///
/// It also holds new work (a manual run, job runs, Shortcuts actions) from the service call's start until the app
/// quits for the relaunch: a run started then would be cut off by the quit, or offered for resuming in the new
/// instance while this one still converts it. A failed install releases it; so does the app when the old version
/// stays on disk (`releaseNewWork`), and Relaunch holds it again (`holdNewWork`).
@MainActor
public final class InstallActivity {
    nonisolated public static let holdMessage = "imageconverter is installing an update. Try again once it has restarted."

    private var depth = 0
    private var holding = false

    public init() {}

    public var isInstalling: Bool { depth > 0 }

    /// Why new work can't start now, or nil.
    public var newWorkRefusal: String? { holding ? Self.holdMessage : nil }

    /// Called on the main actor each time a hold ends (not when nothing was held): the app re-arms the job watchers
    /// and schedules the hold switched off.
    public var onRelease: (() -> Void)?

    public func holdNewWork() { holding = true }

    public func releaseNewWork() {
        guard holding else { return }
        holding = false
        onRelease?()
    }

    public func perform<T>(_ body: () async throws -> T) async rethrows -> T {
        depth += 1
        holding = true
        defer { depth -= 1 }
        do {
            return try await body()
        } catch {
            releaseNewWork()
            throw error
        }
    }
}
