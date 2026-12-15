import XCTest
@testable import ImageconverterCore

/// The preview reads the items before the selected one only when a counter token needs their numbers.
final class ConditionPreviewCounterTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = try TestImages.tempDir().resolvingSymlinksInPath()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func items(_ count: Int) throws -> [InputItem] {
        try (0..<count).map { number in
            let url = root.appendingPathComponent("img\(number).jpg")
            try TestImages.write(TestImages.make(width: 40, height: 20), to: url, type: .jpeg)
            return InputItem(source: url, relativeDirectory: "")
        }
    }

    private func skipDogs(_ then: [ConditionalAction] = [.skip]) -> Pipeline {
        let step = ConditionalStep(conditions: [Condition(.shows(LabelMatch(["dog"])))], then: then)
        return Pipeline(steps: [PipelineStep(operation: .condition(step))], output: OutputSettings(format: .jpeg))
    }

    func testWithoutACounterTokenOnlyTheSelectedItemIsAnalysed() async throws {
        let items = try items(12)
        let analyzer = FakeImageAnalyzer()
        let cache = ItemFactsCache(analysis: ImageAnalysisCache(analyzer: analyzer))
        var pipeline = skipDogs()
        pipeline.rename = RenameOptions(isEnabled: true, isIncluded: true, pattern: "{name}_x")
        let preview = await cache.preview(of: 11, in: items, pipeline: pipeline)
        XCTAssertEqual(preview?.counterIndex, 11)
        XCTAssertEqual(analyzer.recorded.count, 1, "only the selected item is analysed")
        let reads = await cache.readCount
        XCTAssertEqual(reads, 1)
    }

    func testACounterTokenStillCountsSkippedItems() async throws {
        let items = try items(4)
        let analyzer = FakeImageAnalyzer(ImageAnalysis(labels: [ImageLabel("dog", confidence: 0.9)]))
        let cache = ItemFactsCache(analysis: ImageAnalysisCache(analyzer: analyzer))
        // Every image shows a dog, so all are skipped; the note uses the counter.
        var pipeline = skipDogs([.skip, .note("n{counter}")])
        pipeline.steps.append(PipelineStep(operation: .condition(
            ConditionalStep(conditions: [Condition(.shows(LabelMatch(["cat"])))], then: [.note("{seq}")]))))
        let preview = await cache.preview(of: 3, in: items, pipeline: pipeline)
        XCTAssertEqual(preview?.counterIndex, 0)
        XCTAssertEqual(analyzer.recorded.count, 4)
    }

    func testUsesCounterLooksEverywhereTheTokenCanBe() throws {
        XCTAssertFalse(Pipeline().usesCounter(presets: .builtInsOnly))
        var pipeline = Pipeline()
        pipeline.rename = RenameOptions(isEnabled: false, isIncluded: true, pattern: "{counter}")
        XCTAssertFalse(pipeline.usesCounter(presets: .builtInsOnly), "a switched-off rename doesn't count")
        pipeline.rename.isEnabled = true
        XCTAssertTrue(pipeline.usesCounter(presets: .builtInsOnly))
        pipeline.rename.pattern = "{seq}"
        XCTAssertTrue(pipeline.usesCounter(presets: .builtInsOnly))
        pipeline.rename.pattern = "{name}_counter"
        XCTAssertFalse(pipeline.usesCounter(presets: .builtInsOnly))

        for action: ConditionalAction in [.subfolder("{counter:000}"), .note("#{seq}"),
                                          .rename(RenameOptions(isEnabled: false, pattern: "{counter}"))] {
            XCTAssertTrue(skipDogs([.skip, action]).usesCounter(presets: .builtInsOnly), "\(action)")
        }
        XCTAssertFalse(skipDogs([.skip, .finderTags(["{counter}"])]).usesCounter(presets: .builtInsOnly),
                       "tags aren't token-rendered")
        var disabled = skipDogs([.skip, .note("{counter}")])
        disabled.steps[0].isEnabled = false
        XCTAssertFalse(disabled.usesCounter(presets: .builtInsOnly))

        var variant = Pipeline()
        variant.extraOutputs = [OutputVariant(subfolder: "{counter}")]
        XCTAssertTrue(variant.usesCounter(presets: .builtInsOnly))
        variant.extraOutputs = [OutputVariant(destination: .subfolder("x/{seq}"))]
        XCTAssertTrue(variant.usesCounter(presets: .builtInsOnly))
    }

    func testUsesCounterFollowsAPresetAction() throws {
        let folder = root.appendingPathComponent("presets", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var applied = Pipeline()
        applied.rename = RenameOptions(isEnabled: true, isIncluded: true, pattern: "{counter}")
        let preset = Preset(name: "Numbered", pipeline: applied)
        try PresetStore(directory: folder).save(preset)
        let pipeline = skipDogs([.skip, .preset(PresetLink(preset))])
        XCTAssertTrue(pipeline.usesCounter(presets: .folder(folder)))
        XCTAssertFalse(pipeline.usesCounter(presets: .builtInsOnly), "a missing preset renames nothing")
    }
}
