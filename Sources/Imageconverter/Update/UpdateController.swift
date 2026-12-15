import AppKit
import Observation
import ImageconverterCore

/// Update state for the About window and the update sheets. Nothing goes online before the user says so: at the
/// first launch it asks once whether to check when the app starts (`updateCheckOnLaunch`, absent until answered);
/// Check Now always works. A launch check is silent when up to date or on an error; Check Now reports both.
@MainActor @Observable
final class UpdateController {
    static let shared = UpdateController(defaults: AppDefaults.store)
    static let launchKey = "updateCheckOnLaunch"

    enum Status: Equatable {
        case idle
        case checking
        case upToDate(String)
        case available(AppVersion)
        case downloading(received: Int64, total: Int64)
        case verifying
        case installing
        /// Installed, but the old version could not be removed (the note); waits for the user to relaunch.
        case installedWithNote(String)
        case failed(String)
    }

    /// What the main window shows as its update sheet (one at a time, never over the interrupted-batch sheet).
    enum MainSheet: String, Identifiable {
        case launchQuestion, offer
        var id: String { rawValue }
    }

    private(set) var status: Status = .idle
    /// The release offered in the update sheet.
    private(set) var offer: UpdateRelease?
    /// Where the offer sheet is shown: the About window after Check Now, else the main window.
    private(set) var offerInAbout = false
    var showsLaunchQuestion = false
    /// Set by the app: whether a batch, a job run or a Shortcuts action is going (installing and relaunching are
    /// refused then).
    @ObservationIgnored var isRunning: () -> Bool = { false }
    /// Set by the app: shows a message in the main window (a toast), so a refused relaunch is seen there too and not
    /// only in the About window.
    @ObservationIgnored var notify: (_ text: String) -> Void = { _ in }
    /// Set while the installer service call runs (staging and swapping the app): quitting then only offers to wait
    /// (`QuitCoordinator`, Core `QuitPolicy`).
    @ObservationIgnored let installActivity = InstallActivity()

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var workFolder: URL?
    @ObservationIgnored private var launched = false

    /// The stored answer; nil until the first-launch question was answered.
    private(set) var launchAnswer: Bool?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        launchAnswer = defaults.object(forKey: Self.launchKey) as? Bool
    }

    /// The About window's checkbox.
    var checkOnLaunch: Bool {
        get { launchAnswer ?? false }
        set {
            launchAnswer = newValue
            defaults.set(newValue, forKey: Self.launchKey)
        }
    }

    /// The main window's update sheet right now.
    var mainSheet: MainSheet? {
        if showsLaunchQuestion { return .launchQuestion }
        return offer != nil && !offerInAbout ? .offer : nil
    }

    var isBusy: Bool {
        switch status {
        case .checking, .downloading, .verifying, .installing: true
        default: false
        }
    }

    // MARK: Launch

    /// Once per launch, when the main window appears: ask, check silently, or nothing.
    func launch() {
        guard !launched else { return }
        launched = true
        // A download left by an interrupted update: let the installer service clear its own leftovers too.
        if UpdateVerifier.removeStaleFolders() { UpdateInstaller.cleanUp() }
        switch UpdateInstallPlan.shouldCheckOnLaunch(answer: launchAnswer) {
        case .ask: showsLaunchQuestion = true
        case .check: check(reporting: false)
        case .skip: break
        }
        #if DEBUG
        // Test aid: `-debugQuitForRelaunch` runs the relaunch's quit step 3 s after launch, with whatever sheet is up
        // (a fresh `-debugDefaultsSuite` shows the launch question).
        if CommandLine.arguments.contains("-debugQuitForRelaunch") {
            Task {
                try? await Task.sleep(for: .seconds(3))
                UpdateInstaller.quitForRelaunch { message in self.relaunchFailed(message) }
            }
        }
        #endif
    }

    func answerLaunchQuestion(_ yes: Bool) {
        checkOnLaunch = yes
        showsLaunchQuestion = false
        if yes { check(reporting: false) }
    }

    // MARK: Check

    func checkNow() {
        if isInstalledAwaitingRelaunch { return }
        check(reporting: true)
    }

    /// Installed, but the old version is still on disk: Relaunch is offered until the app is relaunched.
    var isInstalledAwaitingRelaunch: Bool {
        if case .installedWithNote = status { return true }
        return false
    }

    private func check(reporting: Bool) {
        guard !isBusy else { return }
        guard let current = AppVersion(AppInfo.version) else {
            if reporting { status = .failed("This build's version (\(AppInfo.version)) can't be compared.") }
            return
        }
        status = .checking
        task = Task {
            do {
                let release = try await UpdateClient.latestRelease(current: current)
                guard !Task.isCancelled else { return }
                if let release {
                    status = .available(release.version)
                    offer = release
                    offerInAbout = reporting
                } else {
                    status = reporting ? .upToDate(current.description) : .idle
                }
            } catch is CancellationError {
                status = .idle
            } catch {
                status = reporting ? .failed(Self.message(error)) : .idle
            }
        }
    }

    // MARK: Install

    /// Install and Relaunch: check that it can install at all before downloading, then download, check the checksum,
    /// hand the zip to the installer service, relaunch. Any failure leaves the installed app as it was and deletes the
    /// download.
    func install() {
        guard let release = offer, !isBusy else { return }
        do {
            try UpdateInstaller.prepare(isRunning: isRunning)
        } catch {
            status = .failed(Self.message(error))
            return
        }
        status = .downloading(received: 0, total: Int64(-1))
        task = Task {
            var work: URL?
            do {
                let folder = try UpdateVerifier.makeWorkFolder()
                work = folder
                workFolder = folder
                let download = try await UpdateClient.download(release, into: folder) { received, total in
                    Task { @MainActor in self.progress(received: received, total: total) }
                }
                try Task.checkCancellation()
                status = .verifying
                try await UpdateVerifier.checkChecksum(of: download.zip, expected: download.sha256)
                // Later while checking: nothing is installed.
                try Task.checkCancellation()
                status = .installing
                let note = try await installActivity.perform {
                    try await UpdateInstaller.install(zip: download.zip, sha256: download.sha256,
                                                      version: release.version, isRunning: isRunning)
                }
                UpdateVerifier.remove(folder)
                if let note {
                    // This copy keeps running until the user relaunches: work may start again meanwhile.
                    installActivity.releaseNewWork()
                    status = .installedWithNote(note)
                } else {
                    relaunch()
                }
            } catch {
                UpdateVerifier.remove(work)
                // Later (a cancel) is not an error, even when it interrupted the download check midway.
                if error is CancellationError || Task.isCancelled {
                    status = .available(release.version)
                } else {
                    status = .failed(Self.message(error))
                }
            }
            if workFolder == work { workFolder = nil }
        }
    }

    /// Opens the installed app as a new instance and quits this one. Refused while anything runs (the new instance
    /// would offer a batch this one is still converting for resuming); from here until the quit nothing new starts
    /// (`InstallActivity`). The update sheet goes first, so nothing shows it again while the app quits.
    func relaunch() {
        installActivity.holdNewWork()
        if case .refused(let reason) = UpdateInstallPlan.canRelaunch(isRunning: isRunning()) {
            installActivity.releaseNewWork()
            status = .installedWithNote(reason)
            notify(reason)
            return
        }
        offer = nil
        offerInAbout = false
        UpdateInstaller.relaunch { message in self.relaunchFailed(message) }
    }

    /// The relaunch didn't finish. The update is on disk, so Relaunch stays offered (in About) with the reason, and
    /// the main window says it too. New work may start again only when the new version didn't open; when it did,
    /// this copy should just be quit.
    private func relaunchFailed(_ failure: UpdateInstaller.RelaunchFailure) {
        if case .notOpened = failure { installActivity.releaseNewWork() }
        status = .installedWithNote(failure.message)
        notify("The update is installed. " + failure.message)
    }

    /// Quitting with an update sheet that came up by itself (the first-launch question, a release the launch check
    /// found) or a waiting offer: AppKit won't quit while a sheet is attached, so these are put away first. The
    /// question is asked again next time; an offer is dropped like Later (a download stops and is deleted). While
    /// the installer service works nothing is put away (quitting then only offers to wait).
    func putAwayForQuit() -> Bool {
        if case .installing = status { return false }
        showsLaunchQuestion = false
        if offer != nil { later() }
        return true
    }

    private func progress(received: Int64, total: Int64) {
        guard case .downloading = status else { return }
        status = .downloading(received: received, total: total)
    }

    /// Later: closes the sheet; a download in progress is stopped and deleted. Ignored while installing (the
    /// sheet can't be closed then; the relaunch clears the offer itself).
    func later() {
        if case .installing = status { return }
        if case .installedWithNote = status { offer = nil; return }
        task?.cancel()
        task = nil
        UpdateVerifier.remove(workFolder)
        workFolder = nil
        if let offer { status = .available(offer.version) }
        offer = nil
    }

    // MARK: Wording

    var statusText: String? {
        switch status {
        case .idle: nil
        case .checking: "Checking…"
        case .upToDate(let version): "You're up to date (\(version))."
        case .available(let version): "Version \(version) is available."
        case let .downloading(received, total):
            total > 0 ? "Downloading… \(Self.bytes(received)) of \(Self.bytes(total))" : "Downloading… \(Self.bytes(received))"
        case .verifying: "Checking the download…"
        case .installing: "Installing…"
        case .installedWithNote(let note): "The update is installed. \(note)"
        case .failed(let message): message
        }
    }

    var isFailure: Bool {
        if case .failed = status { return true }
        return false
    }

    private static func bytes(_ count: Int64) -> String { ByteCountFormatter.string(fromByteCount: count, countStyle: .file) }

    private static func message(_ error: Error) -> String {
        (error as? UpdateError)?.message ?? error.localizedDescription
    }
}
