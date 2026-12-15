import CoreGraphics
import Foundation

/// A rendered before/after pair for the preview pane. Both images fit within the renderer's
/// `displayMax` on the long side; the sizes are the true (full-resolution) ones.
public struct PreviewResult: @unchecked Sendable {
    public let before: CGImage
    public let after: CGImage
    /// The rendered item's file, so a caller can tell which item this result belongs to.
    public let source: URL
    public let sourceName: String
    public let outputName: String
    public let sourceSize: (Int, Int)
    public let outputSize: (Int, Int)
    /// Where this item would be written (planned alone, so no collision numbers).
    public let outputURL: URL
    /// The source file's size on disk.
    public let sourceFileSize: Int?
    /// What the batch would do with this item once its conditions are resolved; for a copy or a skip the
    /// after image is the before image.
    public let disposition: Disposition
    /// "Skipped by a condition" / "Copied unchanged" / "Converted instead of copied…"; nil when simply processed.
    public let statusNote: String?
    /// The extra outputs' file names as planned with it (`Thumbnail: thumbs/a_thumb.jpg`), in order.
    public var extraOutputNames: [String] = []
    /// Set when the Metadata step generates alt text: what `PreviewRenderer.altText(for:)` asks the model about.
    public var altTextRequest: AltTextRequest?
    /// "Block size raised to keep 1 area unreadable": a Redact step's old fixed pixel size was drawn larger.
    public var redactSizeNote: String?
    /// True for a quick stand-in (`PreviewRenderer.renderProxy`) that the exact render replaces; the sizes and names
    /// are the exact ones, only the images were made from a smaller decode.
    public var isProxy = false
    /// The histograms of the shown `before`/`after` images; set by the app after each render (off the main actor).
    public var beforeHistogram: ImageHistogram?
    public var afterHistogram: ImageHistogram?

    /// This result with the histograms of its display images (one computation when both sides are the same image).
    public func withHistograms() -> PreviewResult {
        var copy = self
        let before = ImageHistogram.compute(self.before)
        copy.beforeHistogram = before
        copy.afterHistogram = self.after === self.before ? before : ImageHistogram.compute(self.after)
        return copy
    }
}

/// The preview's alt text question: the rendered result as the model sees it, and a key for this file version and
/// these pixel steps (the answer is cached under it).
public struct AltTextRequest: @unchecked Sendable, Equatable {
    public let key: String
    let image: CGImage
    /// Why the batch wouldn't ask the model for this pipeline (`MetadataOptions.altTextSkipReason`); the preview then
    /// doesn't either.
    var skipReason: String?

    public static func == (lhs: AltTextRequest, rhs: AltTextRequest) -> Bool { lhs.key == rhs.key }
}

public enum PreviewOutcome: Sendable {
    case ready(PreviewResult)
    case failed(reason: String)
}

/// Renders the preview of one item through the same load and apply path as the batch (no encode).
/// It keeps the decoded source of the last item and the watermark images of the last pipeline.
public actor PreviewRenderer {
    /// Sources above this many pixels are rendered without being cached.
    static let maxCachedPixels = SourceCache.maxCachedPixels
    /// A proxy is decoded with at least this long a side (or the display size, if larger).
    public static let proxyMinimumLongSide = 1600

    /// Identifies a file's content cheaply: a rewritten file changes its date or size.
    struct FileKey: Equatable {
        let url: URL
        let modified: Date?
        let size: Int?

        init(_ url: URL) {
            let values = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            self.url = url
            modified = values?.contentModificationDate
            size = values?.fileSize
        }
    }

    private struct CachedSource {
        let key: FileKey
        let image: CGImage
        let display: CGImage
        /// The header properties, for the watermark's tokens.
        let properties: [String: Any]
    }

    let maxPixels: Int
    let displayMax: Int
    let proxyMinimum: Int
    /// The display copy of the shared full decode (`sources`).
    private var cachedSource: CachedSource?
    /// The last proxy's source (`renderProxy`).
    var proxySource: ProxySource?
    private var cachedAssets: WatermarkAssets?
    private var cachedAssetKeys: [FileKey]?
    let detector: any VisionDetector
    let enlarger: any SuperResolutionScaler
    private let altTextGenerator: any AltTextGenerator
    /// Generated alt text per file version and pixel steps (the model takes seconds; editing other settings
    /// mustn't ask again). Failures are kept too, except a timeout or cancel, which are asked again.
    private var altTexts: [String: AltTextOutcome] = [:]
    /// How many times the model was asked (for tests).
    private(set) var altTextRequests = 0
    /// Detected crop focus per file version and step input, so editing doesn't run Vision again.
    let focusCache = FocusCache()
    /// Redact detections per file version and step input.
    let redactCache = RedactCache()
    /// ML enlarge results per file version and step input (purged with the source).
    let enlargeCache = EnlargeCache()
    /// The last full-size decode, shared with the size estimate and the quality ladder.
    let sourceCache = SourceCache()
    /// These caches, for the size estimate and the quality ladder of the same items (`PreviewCaches`).
    public nonisolated var caches: PreviewCaches {
        PreviewCaches(focus: focusCache, redact: redactCache, enlarge: enlargeCache, sources: sourceCache)
    }
    /// How many times a source was decoded at full size, by the preview or the estimate (for tests).
    var decodeCount: Int { sourceCache.decodeCount }
    /// How many times the watermark images were loaded (for tests).
    private(set) var assetLoadCount = 0

    public init(maxPixels: Int = ImageLoader.defaultMaxPixels, displayMax: Int = 1600,
                proxyMinimum: Int = PreviewRenderer.proxyMinimumLongSide,
                detector: any VisionDetector = SystemVisionDetector(),
                enlarger: any SuperResolutionScaler = SystemSuperResolution.shared,
                altText: any AltTextGenerator = AltText.standardGenerator) {
        self.maxPixels = maxPixels
        self.displayMax = max(1, displayMax)
        self.proxyMinimum = max(1, proxyMinimum)
        self.detector = detector
        self.enlarger = enlarger
        self.altTextGenerator = altText
    }

    /// The alt text the batch would write for `request`'s image: cached per file version and pixel steps,
    /// generated otherwise (seconds; the preview shows "Generating…" meanwhile). The same model, prompt, size,
    /// sanitiser, timeout and app-wide gate as the batch (`AltTextModelGate`: its turn comes before the batches'
    /// waiting items, never beside another call).
    public func altText(for request: AltTextRequest) async -> AltTextOutcome {
        if let reason = request.skipReason { return .failed(reason) }
        if let cached = altTexts[request.key] { return cached }
        if let reason = altTextGenerator.availability.reason { return .failed(reason) }
        altTextRequests += 1
        let outcome = await AltText.generate(for: request.image, with: altTextGenerator)
        if case .failed(let reason) = outcome, [AltText.timedOut, AltText.notResponding, "cancelled"].contains(reason) {
            return outcome
        }
        if altTexts.count >= 200 { altTexts.removeAll() }
        altTexts[request.key] = outcome
        return outcome
    }

    /// The alt text question for `result`, the image `pipeline` made from `item` (nil when no alt text is asked for).
    private func altTextRequest(for item: InputItem, pipeline: Pipeline, result: CGImage) -> AltTextRequest? {
        guard pipeline.metadata.generatesAltText, let image = AltText.modelImage(result) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let steps = (try? encoder.encode(pipeline.steps.filter(\.isEnabled))).flatMap { String(bytes: $0, encoding: .utf8) }
        let skip = pipeline.metadata.altTextSkipReason
        return AltTextRequest(key: FocusCache.sourceKey(for: item.source) + "|" + (steps ?? UUID().uuidString)
                                  + (skip == nil ? "" : "|skip"),
                              image: image, skipReason: skip)
    }

    /// Releases the cached source, watermark images and ML enlarge results and cancels detections nobody waits for
    /// (call when a batch starts or finishes).
    public func purge() {
        enlargeCache.removeAll()
        // A detection left in its grace period mustn't keep Vision busy while a batch runs.
        focusCache.cancelIdleDetections()
        redactCache.cancelIdleDetections()
        cachedSource = nil
        proxySource = nil
        sourceCache.removeAll()
        cachedAssets = nil
        cachedAssetKeys = nil
    }

    /// Renders the before and after of `item`. `outputName` is what `OutputPlanner` would name this
    /// file for `mode` (nil: new-folder mode with no folder yet, named as if a folder existed). It
    /// plans the one item alone, so the batch's collision numbers (`_2`) are not shown.
    /// Conditions are resolved for this item first (from its header), so the preview shows its own branch.
    /// `redactActivity` is told the target while the render waits for a Redact detection, and nil after it.
    public func render(item: InputItem, index: Int, pipeline unresolved: Pipeline, mode: OutputMode? = nil,
                       presets: PresetLibrary = .standard,
                       redactActivity: (@Sendable (RedactTarget?) -> Void)? = nil) async -> PreviewOutcome {
        let cancelled = PreviewOutcome.failed(reason: "Cancelled")
        if Task.isCancelled { return cancelled }
        let resolved = unresolved.withMetadataOverrides(item.metadataOverrides)
            .resolved(forSource: item.source, maxPixels: maxPixels, presets: presets)
        let pipeline = resolved.pipeline
        if resolved.disposition != .process { return unchanged(item: item, index: index, resolved: resolved, mode: mode) }
        let assets = watermarkAssets(for: pipeline)
        if let missing = assets.missingError(for: pipeline) { return .failed(reason: missing.reason) }
        let source: CGImage
        let before: CGImage
        let properties: [String: Any]
        do {
            let loaded = try sourceImages(for: item.source)
            (source, before, properties) = (loaded.image, loaded.display, loaded.properties)
        } catch let error as ConversionError {
            return .failed(reason: error.reason)
        } catch {
            return .failed(reason: ConversionError.unreadable.reason)
        }
        if Task.isCancelled { return cancelled }
        let result: CGImage
        var notes: [String] = []
        do {
            // Synchronous; cancellation is seen between Vision's tiles and while waiting for a shared detection.
            let context = pipeline.watermarkTextContext(source: item.source, properties: properties)
            var focus = caches.context(for: item.source, detector: detector, enlarger: enlarger)
            focus.redactActivity = redactActivity
            result = try pipeline.apply(to: source, assets: assets, textContext: context, focus: focus, notes: &notes)
        } catch let error as ConversionError {
            return .failed(reason: error.reason)
        } catch {
            return .failed(reason: ConversionError.processingFailed("preview").reason)
        }
        if Task.isCancelled { return cancelled }
        // Shown as the main output is written: a format without alpha is flattened like the encoder does (`asWritten`),
        // on the display-size copy (flattening is per pixel, so it's the same picture without a full-size copy).
        guard let after = fit(result).map({ pipeline.asWritten($0, for: pipeline.output.format) }) else {
            return .failed(reason: ConversionError.processingFailed("preview").reason)
        }
        var ready = processed(item: item, index: index, resolved: resolved, mode: mode,
                              shown: Shown(before: before, after: after, sourceSize: (source.width, source.height),
                                           outputSize: (result.width, result.height)))
        ready.altTextRequest = altTextRequest(for: item, pipeline: pipeline, result: result)
        ready.redactSizeNote = notes.first(where: RedactOptions.isRaisedNote)
        return .ready(ready)
    }

    /// The images and true sizes of a processed item's result.
    struct Shown {
        let before: CGImage
        let after: CGImage
        let sourceSize: (Int, Int)
        let outputSize: (Int, Int)
    }

    /// A processed item's result with its names, sizes and extra outputs.
    func processed(item: InputItem, index: Int, resolved: ResolvedPipeline, mode: OutputMode?,
                   shown: Shown) -> PreviewResult {
        let (destination, outputName) = outputDestination(for: item, index: index, resolved: resolved, mode: mode)
        let fileSize = (try? item.source.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        var ready = PreviewResult(
            before: shown.before, after: shown.after, source: item.source, sourceName: item.source.lastPathComponent,
            outputName: outputName, sourceSize: shown.sourceSize, outputSize: shown.outputSize,
            outputURL: destination, sourceFileSize: fileSize, disposition: .process, statusNote: resolved.statusNote)
        ready.extraOutputNames = extraOutputNames(for: item, index: index, resolved: resolved, primary: destination)
        return ready
    }

    /// A copied or skipped item: the source on both sides, nothing applied.
    private func unchanged(item: InputItem, index: Int, resolved: ResolvedPipeline, mode: OutputMode?) -> PreviewOutcome {
        let loaded: CachedSource
        do { loaded = try sourceImages(for: item.source) } catch let error as ConversionError {
            return .failed(reason: error.reason)
        } catch {
            return .failed(reason: ConversionError.unreadable.reason)
        }
        let (destination, name) = resolved.disposition == .copyOriginal
            ? outputDestination(for: item, index: index, resolved: resolved, mode: mode)
            : (item.source, item.source.lastPathComponent)
        let size = (loaded.image.width, loaded.image.height)
        let fileSize = (try? item.source.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        return .ready(PreviewResult(
            before: loaded.display, after: loaded.display, source: item.source, sourceName: item.source.lastPathComponent,
            outputName: resolved.disposition == .skip ? ConditionalStep.skippedReason : name, sourceSize: size,
            outputSize: size, outputURL: destination, sourceFileSize: fileSize, disposition: resolved.disposition,
            statusNote: resolved.statusNote))
    }

    /// Where the item would be written, and its name as shown: with a subfolder, `Portraits/IMG_1.jpg`.
    private func outputDestination(for item: InputItem, index: Int, resolved: ResolvedPipeline,
                                   mode: OutputMode?) -> (URL, String) {
        let pipeline = resolved.pipeline
        let copy = resolved.disposition == .copyOriginal
        let base = RenameRendering.baseName(for: item, index: index, pipeline: pipeline, isCopy: copy,
                                            labels: resolved.labels)
        let folders = mode == .overwrite ? [] : RenameRendering.extras(for: item, index: index, job: resolved).subfolder
        let target = copy ? OutputTarget.copyOfOriginal(item, baseName: base, subfolder: folders)
            : OutputTarget(item: item, format: pipeline.output.format, baseName: base, subfolder: folders)
        let plan = OutputPlanner.plan(
            [target], mode: mode ?? .newFolder(FileManager.default.temporaryDirectory), fileExists: { _ in false })
        guard let destination = plan.first?.destination else { return (item.source, item.source.lastPathComponent) }
        let name = (target.subfolder + [destination.lastPathComponent]).joined(separator: "/")
        // No mode yet: show the name in the source's own folder (planning there would call it `a_2`).
        if mode == nil {
            let folder = target.subfolder.reduce(item.source.deletingLastPathComponent()) {
                $0.appendingPathComponent($1, isDirectory: true)
            }
            return (folder.appendingPathComponent(destination.lastPathComponent), name)
        }
        return (destination, name)
    }

    /// The item's extra outputs, named as the batch would name them next to `primary` (planned alone, so no
    /// collision numbers), with the folder below the primary output's one: `Thumbnail: thumbs/a_thumb.jpg` (an output
    /// in another folder shows that folder's name: `Web: site/a_web.jpg`).
    private func extraOutputNames(for item: InputItem, index: Int, resolved: ResolvedPipeline,
                                  primary: URL) -> [String] {
        let variants = OutputVariant.validated(resolved.pipeline.extraOutputs).kept
        guard !variants.isEmpty else { return [] }
        var job = resolved
        job.pipeline.extraOutputs = variants
        let base = RenameRendering.baseName(for: item, index: index, pipeline: resolved.pipeline, labels: resolved.labels)
        let target = VariantTarget(variants: variants, baseName: base,
                                   subfolders: RenameRendering.variantFolders(for: item, index: index, job: job))
        let plan = PlannedOutput(item: item, destination: primary, replacesSource: false, trashesSource: false)
        let planned = OutputPlanner.planVariants([target], primaries: [plan], fileExists: { _ in false }).plans.first ?? []
        let folder = primary.deletingLastPathComponent().standardizedFileURL.path
        return planned.map { variant in
            let path = variant.destination.standardizedFileURL.path
            // Another folder (its own Save to): that folder's name and the file.
            let shown = path.hasPrefix(folder + "/") ? String(path.dropFirst(folder.count + 1))
                : variant.variant.destination == nil ? variant.destination.lastPathComponent
                : "\(variant.destination.deletingLastPathComponent().lastPathComponent)/"
                    + variant.destination.lastPathComponent
            return "\(variant.variant.displayName): \(shown)"
        }
    }

    /// The full-size source (the shared decode) and its display copy.
    private func sourceImages(for url: URL) throws -> CachedSource {
        let key = FileKey(url)
        let loaded = try sourceCache.load(url, maxPixels: maxPixels)
        if let cachedSource, cachedSource.key == key, cachedSource.image === loaded.image { return cachedSource }
        cachedSource = nil
        let image = loaded.image
        guard let display = fit(image) else { throw ConversionError.processingFailed("preview") }
        let decoded = CachedSource(key: key, image: image, display: display, properties: loaded.properties)
        if image.width <= Self.maxCachedPixels / max(1, image.height) { cachedSource = decoded }
        return decoded
    }

    private func watermarkAssets(for pipeline: Pipeline) -> WatermarkAssets {
        let keys = pipeline.steps.compactMap { step -> FileKey? in
            guard step.isEnabled, case .watermark(let options) = step.operation,
                  case .image(let watermark) = options.content else { return nil }
            return FileKey(URL(fileURLWithPath: watermark.path))
        }
        if let cachedAssets, cachedAssetKeys == keys, !cachedAssets.hasMissing(for: pipeline) { return cachedAssets }
        assetLoadCount += 1
        let assets = WatermarkAssets.load(for: pipeline, maxPixels: maxPixels)
        cachedAssets = assets
        cachedAssetKeys = keys
        return assets
    }

    /// `image` scaled down to fit `displayMax` on the long side (unchanged when it already fits).
    func fit(_ image: CGImage) -> CGImage? { Self.fit(image, displayMax: displayMax) }

    /// `image` scaled down to fit `displayMax` on the long side (unchanged when it already fits).
    static func fit(_ image: CGImage, displayMax: Int) -> CGImage? {
        let longSide = max(image.width, image.height)
        guard longSide > displayMax else { return image }
        let scale = Double(displayMax) / Double(longSide)
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let ctx = ImageOps.makeContext(width: width, height: height, like: image) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }
}
