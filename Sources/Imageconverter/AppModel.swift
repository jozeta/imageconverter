import AppKit
import CoreGraphics
import Observation
import ImageconverterCore

@MainActor @Observable
final class AppModel {
    var items: [InputItem] = [] { didSet { itemsChanged(from: oldValue) } }
    /// The metadata panel: open or closed, the row to highlight, the images with changes (`AppModel+MetadataOverrides`).
    let inspector: InspectorState
    let privacy = PrivacyState()  // the privacy scan's results and panel (`AppModel+Privacy.swift`)
    /// The preview's histogram panel and clipping overlay (`HistogramPanel.swift`).
    let histogram: HistogramState
    /// The selected preset and the pipeline being edited; both are saved to `UserDefaults` on every change.
    var session: PresetSession {
        didSet { persist() }
    }
    /// The image steps and output format being edited (the session's pipeline).
    /// The pipeline being edited, carrying the selected preset's name for `{preset}` (not saved, not compared).
    var pipeline: Pipeline {
        get { session.pipeline.named(session.selected?.name) }
        set { session.pipeline = newValue }
    }
    /// The user's saved presets, sorted by name; the built-ins are in `PresetStore.builtIns`.
    var userPresets: [Preset] = []
    /// Set by Save (⌘S) on a built-in or ad hoc pipeline; the preset bar shows its "Save as" sheet.
    var isSavingAs = false
    var progress: BatchProgress?
    /// The last run in the shared report model (summary plus one entry per file); cleared by a new run or Clear.
    var runReport: ProcessingReport?
    var isRunning = false
    /// The drops/pickers still being scanned off the main actor, and found items waiting for a run to end.
    private(set) var adds = ItemAdds()
    var isAdding: Bool { adds.isAdding }
    let toasts = LGToastCenter()
    /// The before/after zoom, shared by both preview sides and the View menu.
    let zoom = ZoomController()
    /// Comparison mode, batch browser mode and the selected item's difference and quality renders.
    let compare: CompareController
    /// "Example: name.ext" for the Rename editor; see `refreshRenameExample()`.
    var renameExample = ""

    /// The selected image (index into `items`); see `selectedItemIndex` for the clamped value.
    var selectedIndex = 0
    /// The latest preview, kept on screen while the next one renders.
    var previewResult: PreviewResult?
    /// Why the last render failed (nil when it succeeded).
    var previewFailure: String?
    /// The name of the item whose render failed, shown when there is no result for it.
    var previewFailureName: String?
    var isRenderingPreview = false
    /// What the preview's render is waiting to find (a Redact step's detection), shown in the preview header.
    var previewDetecting: RedactTarget?
    /// The shown preview's generated alt text, or that it is being generated (see `AppModel+AltText.swift`).
    var previewAltText: PreviewAltText?
    /// Original and estimated output size of the selected item (see `AppModel+Estimate.swift`).
    var sizeEstimate: SizeEstimate?
    @ObservationIgnored private var runInfo = (total: 0, started: Date(), mode: "")
    /// True while the estimate for the selected item is being computed.
    var isEstimating = false
    /// Set when the last estimate failed (shown as a dash).
    var estimateFailed = false
    /// Why the last estimate failed, when it is worth telling (e.g. a maximum size that can't be met).
    var estimateFailure: String?
    /// Bumped when a filmstrip thumbnail has loaded, so cells refresh (see `AppModel+Preview.swift`).
    var thumbnailTick = 0
    /// Bumped when cached thumbnails were evicted because files changed on disk; cells key their load task on it.
    var thumbnailEpoch = 0
    var previewCollapsed: Bool {
        didSet { defaults.set(previewCollapsed, forKey: Self.previewCollapsedKey) }
    }
    var pipelineCollapsed: Bool {
        didSet { defaults.set(pipelineCollapsed, forKey: Self.pipelineCollapsedKey) }
    }
    /// The Output panel's collapsed state and chosen height (its grab handle, View menu).
    let outputPanel: OutputPanelState
    /// Two workers and a quarter of the memory budget; also stops the preview during a run. Applies to a
    /// running batch from its next item on (see `AppModel+Performance.swift`).
    var lowMemoryMode: Bool {
        didSet {
            defaults.set(lowMemoryMode, forKey: Self.lowMemoryModeKey)
            lowMemoryModeChanged()
        }
    }
    /// Stages, throughput and resources of the running (or last) batch.
    let monitor = RunMonitor()
    /// An unfinished batch found at launch (see `AppModel+Performance.swift`); the sheet shows while `shows…` is set.
    var interruptedRun: RunJournal?
    /// Bumped after every run, so views keyed by a source file's version look again (the metadata panel; an
    /// Overwrite originals run rewrites the file at the same URL).
    var filesRevision = 0
    var showsInterruptedRun = false

    @ObservationIgnored var task: Task<Void, Never>?
    @ObservationIgnored var previewTask: Task<Void, Never>?
    @ObservationIgnored var previewGeneration = 0
    /// The item the last preview was scheduled for: another one renders at once, an edit after `PreviewTiming.editDelay`.
    @ObservationIgnored var previewScheduledSource: URL?
    @ObservationIgnored var estimateTask: Task<Void, Never>?
    @ObservationIgnored var estimateKey: EstimateKey?
    /// Sizes the main window to its panels and animates the preview and pipeline toggles.
    @ObservationIgnored let windowSizer: WindowSizer
    @ObservationIgnored var previewMode: OutputMode?
    @ObservationIgnored let previewRenderer = PreviewRenderer(enlarger: SystemSuperResolution.inApp)
    /// Source facts for the preview's counter number and condition branches (see `AppModel+Preview.swift`).
    @ObservationIgnored let factsCache = ItemFactsCache()
    /// The condition branches and counter number of the item the latest preview shows.
    var previewConditions: ConditionPreview?
    @ObservationIgnored let thumbnailCache: NSCache<NSURL, CGImageBox> = {
        let cache = NSCache<NSURL, CGImageBox>()
        cache.countLimit = 500
        return cache
    }()
    /// Thumbnails being decoded, per `thumbnailEpoch` (a load for a rewritten file isn't blocked by the old one).
    @ObservationIgnored var thumbnailsLoading: Set<ThumbnailLoadKey> = []
    @ObservationIgnored var thumbnailsFailed: Set<URL> = []
    @ObservationIgnored private let defaults: UserDefaults
    /// History saves still being written (`recordRun`); the quit waits for them.
    @ObservationIgnored var pendingHistoryWrites = 0
    @ObservationIgnored var exampleSource: (url: URL, info: RenameSource)?
    @ObservationIgnored var exampleCache: (key: RenameExampleKey, text: String)?
    @ObservationIgnored let presetStore: PresetStore
    static let pipelineKey = "currentPipeline"
    static let selectedPresetKey = "selectedPresetID"
    static let previewCollapsedKey = "previewCollapsed"
    static let pipelineCollapsedKey = "pipelineCollapsed"
    static let lowMemoryModeKey = "lowMemoryMode"
    /// The "When finished" setting, mirrored from `AppSettings` by the main window.
    @ObservationIgnored var afterRunSetting: AfterRunAction = .nothing
    /// Bumped when a run notification is clicked; the sidebar opens the report.
    var reportRequest = 0

    init(defaults: UserDefaults = .standard,
         presetStore: PresetStore = PresetStore(directory: PresetStore.defaultDirectory)) {
        self.defaults = defaults
        self.presetStore = presetStore
        compare = CompareController(defaults: defaults)
        previewCollapsed = defaults.bool(forKey: Self.previewCollapsedKey)
        pipelineCollapsed = defaults.bool(forKey: Self.pipelineCollapsedKey)
        outputPanel = OutputPanelState(defaults: defaults)
        lowMemoryMode = defaults.bool(forKey: Self.lowMemoryModeKey)
        inspector = InspectorState(defaults: defaults)
        histogram = HistogramState(defaults: defaults)
        windowSizer = WindowSizer(previewShown: !defaults.bool(forKey: Self.previewCollapsedKey),
                                  inspectorShown: inspector.isOpen, defaults: defaults)
        let saved = Self.loadPipeline(from: defaults)
        session = PresetSession(selected: nil, pipeline: saved)
        let result = presetStore.loadAll()
        userPresets = PresetStore.userPresets(from: result.presets)
        // A remembered preset is selected again; if the saved pipeline differs it shows as modified.
        if let id = defaults.string(forKey: Self.selectedPresetKey).flatMap(UUID.init(uuidString:)),
           let preset = allPresets.first(where: { $0.id == id }) {
            session = PresetSession(selected: preset, pipeline: saved)
        }
        refreshWatermarkBookmarks()
        announceLoadNotes(saved)
        if !result.skipped.isEmpty {
            let count = result.skipped.count
            toasts.show("Skipped \(count) preset \(count == 1 ? "file" : "files")", type: .info,
                        description: result.skipped.map { "\($0.file): \($0.reason)" }.joined(separator: "\n"))
        }
    }

    func persist() {
        if let data = try? JSONEncoder().encode(session.pipeline) { defaults.set(data, forKey: Self.pipelineKey) }
        if let id = session.selected?.id {
            defaults.set(id.uuidString, forKey: Self.selectedPresetKey)
        } else {
            defaults.removeObject(forKey: Self.selectedPresetKey)
        }
    }

    // MARK: Pipeline editing

    func addStep(_ kind: StepKind) -> PipelineStep {
        let step = PipelineStep(operation: Self.newOperation(kind))
        pipeline.add(step)
        return step
    }

    /// A new step's settings: the kind's defaults, with the user's name in a text watermark.
    static func newOperation(_ kind: StepKind) -> ImageOperation {
        var operation = kind.defaultOperation
        let fullName = NSFullUserName().trimmingCharacters(in: .whitespacesAndNewlines)
        if case .watermark(var options) = operation, !fullName.isEmpty {
            options.content = .text(TextWatermark(text: "© " + fullName))
            operation = .watermark(options)
        }
        return operation
    }

    /// Drag and drop: puts `id` where `target` is now.
    /// Returns false when either id is not a current step.
    func moveStep(_ id: PipelineStep.ID, to target: PipelineStep.ID) -> Bool {
        guard let from = pipeline.steps.firstIndex(where: { $0.id == id }),
              let dest = pipeline.steps.firstIndex(where: { $0.id == target }) else { return false }
        guard from != dest else { return true }
        let step = pipeline.steps.remove(at: from)
        pipeline.steps.insert(step, at: dest)
        return true
    }

    func clear() {
        guard !isRunning else { return }
        adds.clear()
        items = []
        selectedIndex = 0
        thumbnailCache.removeAllObjects()
        thumbnailsFailed = []
        thumbnailEpoch += 1  // decodes still running for the cleared items aren't cached
        compare.clear()
        resetPreview()
        cancelEstimate()
        progress = nil
        runReport = nil
        monitor.reset()
        Task { await factsCache.removeAll(); await privacy.cache.removeAll() }
    }

    func run(settings: AppSettings) {
        guard !isRunning, !isAdding, !items.isEmpty, variantsCanRun(), confirmDiscardingInterruptedRun() else { return }
        if settings.modeKind == .newFolder, !Self.isExistingDirectory(settings.outputFolder) {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.message = "Choose output folder"
            panel.prompt = "Choose"
            guard panel.runModal() == .OK, let url = panel.url else {
                toasts.show("Choose an output folder to run", type: .info)
                return
            }
            settings.outputFolder = url
        }
        guard let mode = settings.outputMode else { return }
        let batch = items, pipeline = pipeline, presetName = session.selected?.name
        Task { await startRun(batch, pipeline: pipeline, mode: mode, presetName: presetName) }
    }

    /// Runs `batch` with `pipeline` (Run, or a service, script, link or resume with its own files and preset),
    /// showing progress and the report like Run. In the sandbox it first asks for any folder the run needs that
    /// the app can't use yet (`AccessStore.ensureAccess`; `quietAccess`: the caller reports a refusal itself).
    /// `completion` gets the report.
    @discardableResult
    /// `external`: started by a service, script or link, so refusals say "Open imageconverter…".
    func startRun(_ batch: [InputItem], pipeline: Pipeline, mode: OutputMode, presetName: String?,
                  quietAccess: Bool = false, external: Bool = false,
                  completion: (@MainActor (BatchReport) -> Void)? = nil) async -> AppRunStart {
        // One item per file, so the run's event indices match this list (the runner deduplicates the same way).
        let batch = InputItem.unique(batch)
        // `{preset}` names the preset the run uses (a service or link runs a preset that isn't selected).
        guard !isRunning, !batch.isEmpty else { return .busy }
        guard !refusedForUpdate() else { return .busy }
        // Extra outputs' folders resolved once (moved ones followed) and unconfirmed ones asked for again.
        guard let (pipeline, variantFolders) = confirmVariantFolders(pipeline, named: presetName) else {
            return .noAccess
        }
        guard await AccessStore.shared.ensureAccess(sources: batch.map(\.source), mode: mode,
                                                    extraOutputs: pipeline.extraOutputs, toasts: toasts,
                                                    quiet: quietAccess) else {
            return .noAccess
        }
        // The panels run a modal loop: another request may have started a run, or an update its install, meanwhile.
        guard !isRunning, !refusedForUpdate() else { return .busy }
        runInfo = (batch.count, Date(), mode.kind.rawValue)
        isRunning = true
        let control = BatchControl(lowMemory: lowMemoryMode)
        let presets = presetLibrary
        monitor.prepare(control: control, overwriting: mode == .overwrite)
        // The preview stays alive, at a higher priority than the batch, unless `previewAllowed` says otherwise.
        if !previewAllowed {
            resetPreview()
            cancelEstimate()
        }
        runReport = nil
        progress = BatchProgress(completed: 0, failed: 0, total: batch.count)
        interruptedRun = nil  // this run's journal replaces the old one
        // Batch work is `.utility` so the UI and the preview (`.userInitiated`) stay responsive.
        task = Task(priority: .utility) { [weak self] in
            let pixels = await Self.sourcePixels(of: batch)
            guard let events = self?.monitor.begin(sourcePixels: pixels) else { return }
            let report = await BatchRunner.run(batch, pipeline: pipeline, mode: mode, control: control,
                                               journal: AppDefaults.journalURL, presets: presets,
                                               enlarger: external ? SystemSuperResolution.shared : SystemSuperResolution.inApp,
                                               variantFolders: variantFolders,
                                               progress: { update in
                // `.userInitiated`: inheriting the batch's `.utility` would let the bar lag behind the workers.
                Task(priority: .userInitiated) { @MainActor in
                    // Updates can arrive out of order; only move forward.
                    guard let self, self.isRunning, update.completed > (self.progress?.completed ?? 0) else { return }
                    self.progress = update
                }
            }, events: events)
            self?.finish(report, presetName: presetName)
            completion?(report)
        }
        return .started
    }

    private func finish(_ report: BatchReport, presetName: String?) {
        isRunning = false
        task = nil
        monitor.end()
        Task { await previewRenderer.purge() }
        schedulePreview(mode: previewMode)
        scheduleEstimate()
        runReport = ProcessingReport(batch: report, total: runInfo.total, outputMode: runInfo.mode,
                                     presetName: presetName, startedAt: runInfo.started)
        if let finished = runReport { recordRun(finished) }
        progress = nil
        // Before the missing-file check, so queued files that went away during the run are dropped with the rest.
        addQueuedItems()
        dropMissingItems()
        refreshRewrittenSources()
        let prefix = report.cancelled ? "Cancelled. " : ""
        // Failed files or failed extra outputs make it a warning.
        let (summary, hasProblems) = RunCountsText.runSummary(report)
        toasts.show("\(prefix)\(summary)", type: hasProblems ? .bad : (report.cancelled ? .info : .ok))
        runAfterRunAction(report, summary: summary)
    }
}

/// What `startRun` did (Core `RunStart`: started, busy, or no access to a folder the run needs).
typealias AppRunStart = RunStart

extension AppModel {
    func cancel() { task?.cancel() }

    func removeStep(_ id: PipelineStep.ID) {
        pipeline.steps.removeAll { $0.id == id }
    }

    func moveStep(_ id: PipelineStep.ID, by offset: Int) {
        guard let index = pipeline.steps.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard pipeline.steps.indices.contains(target) else { return }
        pipeline.steps.swapAt(index, target)
    }

    /// Asks for files and folders to add (not while a run is in progress).
    func chooseInputs() {
        guard !isRunning else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    private static func isExistingDirectory(_ url: URL?) -> Bool {
        guard let url else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}

extension AppModel {
    /// An undecodable or missing value gives an empty pipeline with the default output.
    static func loadPipeline(from defaults: UserDefaults) -> Pipeline {
        guard let data = defaults.data(forKey: pipelineKey),
              let pipeline = try? JSONDecoder().decode(Pipeline.self, from: data) else { return Pipeline() }
        return pipeline
    }
}

// MARK: Adding images

extension AppModel {
    /// Scans `urls` off the main actor (large folders), then merges new items in, skipping duplicates, in one change
    /// to the list. `userChosen`: dropped or picked in a panel, so the sandbox lets the app use those folders this
    /// session (false for scripts, services and links, which bring no such permission). Nothing is added while a run
    /// is in progress (drops, Add…, Open With and Services are all refused then); a scan that ends during a run
    /// (started by a service, script or link meanwhile) is added when the run ends. Clear drops a scan in progress.
    func add(_ urls: [URL], userChosen: Bool = true) {
        guard !urls.isEmpty, !isRunning else { return }
        if userChosen { AccessStore.shared.noteAdded(urls) }
        let token = adds.begin()
        let listed = items
        Task { [weak self] in
            // The scan and the files' keys (a stat each) off the main actor, against the list as it is now.
            let found = await Task.detached(priority: .userInitiated) {
                ItemAdds.prepare(InputCollector.collect(urls), against: listed)
            }.value
            guard let self else { return }
            switch self.adds.finish(token, found: found, existing: self.items, running: self.isRunning) {
            case .replace(let merged): self.items = merged
            case .unchanged, .dropped, .queued: break
            }
        }
    }

    /// Adds what was found during the run that just ended.
    private func addQueuedItems() {
        guard let merged = adds.takeQueued(existing: items) else { return }
        items = merged.items
        toasts.show("Added \(merged.added) \(merged.added == 1 ? "image" : "images") that arrived during the run",
                    type: .info)
    }
}
