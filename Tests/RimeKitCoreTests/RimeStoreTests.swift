import XCTest
@testable import RimeKitCore

final class RimeStoreTests: XCTestCase {
    private let fixtureSquirrel = """
    patch:
      style/color_scheme: macos_dark
      style/color_scheme_dark: macos_dark
      style/candidate_list_layout: stacked
      style/font_face: "PingFang SC"
      style/font_point: 16
      style/label_font_point: 12
      style/inline_preedit: true
      style/corner_radius: 12.5
      style/border_height: 8
      style/border_width: 10
      preset_color_schemes:
        macos_dark:
          name: 深色
    """

    private let fixtureDefault = """
    patch:
      schema_list:
        - schema: luna_pinyin
      "menu/page_size": 8
    """

    private let fixtureRimeIce = """
    patch:
      grammar:
        language: amz-v2n3m1-zh-hans
        collocation_max_length: 5
        collocation_min_length: 2
      translator/contextual_suggestions: true
      translator/max_homophones: 7
      translator/max_homographs: 7
    """

    private func makeTempDir(withFixtures: Bool = true) throws -> URL {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("rime-store-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if withFixtures {
            try fixtureSquirrel.write(to: dir.appendingPathComponent("squirrel.custom.yaml"), atomically: true, encoding: .utf8)
            try fixtureDefault.write(to: dir.appendingPathComponent("default.custom.yaml"), atomically: true, encoding: .utf8)
            try fixtureRimeIce.write(to: dir.appendingPathComponent("rime_ice.custom.yaml"), atomically: true, encoding: .utf8)
        }
        return dir
    }

    func testResolveUserDirFallbackAndBackupStorePaths() throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent("rime-home-\(UUID().uuidString)", isDirectory: true)
        let fixtures = fm.temporaryDirectory.appendingPathComponent("rime-fix-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? fm.removeItem(at: fakeHome)
            try? fm.removeItem(at: fixtures)
        }
        try fm.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        try fm.createDirectory(at: fixtures, withIntermediateDirectories: true)

        // Missing ~/Library/Rime -> example mode using fixtures
        let exampleStore = try RimeStore(exampleFixturesDir: fixtures, environment: [:], homeDir: fakeHome)
        XCTAssertTrue(exampleStore.isExampleMode)
        XCTAssertEqual(exampleStore.userDir, fixtures.resolvingSymlinksInPath())

        // Create ~/Library/Rime -> live mode, backups in Application Support
        let liveRime = fakeHome.appendingPathComponent("Library/Rime", isDirectory: true)
        try fm.createDirectory(at: liveRime, withIntermediateDirectories: true)
        let liveStore = try RimeStore(exampleFixturesDir: fixtures, environment: [:], homeDir: fakeHome)
        XCTAssertFalse(liveStore.isExampleMode)
        XCTAssertEqual(liveStore.userDir, liveRime.resolvingSymlinksInPath())
        XCTAssertTrue(liveStore.backupStoreDir.path.hasSuffix("Library/Application Support/rime-kit/backups"))

        // Isolated RIME_USER_DIR -> backups in <userDir>/.rime-kit-backup
        let isolatedDir = try makeTempDir(withFixtures: false)
        defer { try? fm.removeItem(at: isolatedDir) }
        let isolatedStore = try RimeStore(
            exampleFixturesDir: fixtures,
            environment: ["RIME_USER_DIR": isolatedDir.path],
            homeDir: fakeHome
        )
        XCTAssertFalse(isolatedStore.isExampleMode)
        XCTAssertEqual(isolatedStore.backupStoreDir.path, isolatedDir.resolvingSymlinksInPath().appendingPathComponent(".rime-kit-backup").path)
    }

    func testExampleModeRejectsWrites() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RimeStore(userDir: dir, isExampleMode: true)
        XCTAssertThrowsError(try store.applyAppearance(scheme: "macos_dark", layout: .stacked, font: "PingFang SC", pageSize: 5)) { error in
            XCTAssertTrue(error.localizedDescription.contains("示例"))
        }
    }

    func testMissingConfigFilesRejected() throws {
        let dir = try makeTempDir(withFixtures: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RimeStore(userDir: dir)
        XCTAssertEqual(store.missingConfigFiles, ["squirrel.custom.yaml", "default.custom.yaml"])
        XCTAssertThrowsError(try store.applyAppearance(scheme: "macos_dark", layout: .stacked, font: "PingFang SC", pageSize: 5)) { error in
            XCTAssertTrue(error.localizedDescription.contains("squirrel.custom.yaml"))
        }
    }

    func testPresetsEnableDisableAndRestoreBaseline() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RimeStore(userDir: dir)

        let before = try String(contentsOf: dir.appendingPathComponent("rime_ice.custom.yaml"), encoding: .utf8)
        _ = try store.applyPreset(ice: true, wanxiang: true)

        let iceAfter = try String(contentsOf: dir.appendingPathComponent("rime_ice.custom.yaml"), encoding: .utf8)
        let menuAfter = try String(contentsOf: dir.appendingPathComponent("default.custom.yaml"), encoding: .utf8)
        XCTAssertTrue(iceAfter.contains("wanxiang-lts-zh-hans"))
        XCTAssertTrue(menuAfter.contains("schema: rime_ice"))
        XCTAssertTrue(menuAfter.contains("schema: luna_pinyin"))

        _ = try store.applyPreset(ice: false, wanxiang: nil)
        let menuDisabled = try String(contentsOf: dir.appendingPathComponent("default.custom.yaml"), encoding: .utf8)
        XCTAssertFalse(menuDisabled.contains("schema: rime_ice"))
        XCTAssertTrue(menuDisabled.contains("schema: luna_pinyin"))

        // Flood log with >40 noise entries to verify preset-baseline file is used
        var entries = store.loadLog()
        for _ in 0..<45 {
            entries.append(LogEntry(id: nil, action: "噪音", lines: ["噪音"]))
        }
        try store.saveLog(entries)
        XCTAssertEqual(store.loadLog().count, 40)
        XCTAssertFalse(store.loadLog().contains(where: { $0.action.contains("启用万象语法模型") }))

        _ = try store.applyPreset(ice: nil, wanxiang: false)
        let iceRestored = try String(contentsOf: dir.appendingPathComponent("rime_ice.custom.yaml"), encoding: .utf8)
        XCTAssertEqual(iceRestored, before)
    }

    func testFailedDeployRestoresConfigDeletesBadBuildRedeploysAndDropsLog() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let original = try String(contentsOf: dir.appendingPathComponent("squirrel.custom.yaml"), encoding: .utf8)

        final class DeployCounter: @unchecked Sendable {
            var count = 0
        }
        let counter = DeployCounter()

        let store = RimeStore(userDir: dir, deployer: { path in
            counter.count += 1
            if counter.count == 1 {
                let buildDir = path.appendingPathComponent("build", isDirectory: true)
                try FileManager.default.createDirectory(at: buildDir, withIntermediateDirectories: true)
                try "bad build".write(to: buildDir.appendingPathComponent("default.yaml"), atomically: true, encoding: .utf8)
                throw RimeKitError.deployFailed("build failed")
            }
        })

        XCTAssertThrowsError(
            try store.applyAppearance(scheme: "macos_dark", layout: .linear, font: "PingFang SC", pageSize: 8)
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("build failed"))
        }

        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("squirrel.custom.yaml"), encoding: .utf8), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("build/default.yaml").path))
        XCTAssertEqual(counter.count, 2)
        XCTAssertTrue(store.loadLog().isEmpty)
    }

    func testRestoreLatestUndoesReplacedAndAddedFiles() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RimeStore(userDir: dir)

        let replaced = dir.appendingPathComponent("luna.dict.yaml")
        try "old".write(to: replaced, atomically: true, encoding: .utf8)
        _ = try store.commitChange(
            action: "测试替换",
            originals: ["luna.dict.yaml": .data(Data("old".utf8))],
            updated: ["luna.dict.yaml": .data(Data("new".utf8))],
            write: true
        )
        XCTAssertEqual(try String(contentsOf: replaced, encoding: .utf8), "new")
        _ = try store.restoreLatest()
        XCTAssertEqual(try String(contentsOf: replaced, encoding: .utf8), "old")

        let added = dir.appendingPathComponent("lua/demo.lua")
        try FileManager.default.createDirectory(at: added.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "new".write(to: added, atomically: true, encoding: .utf8)
        _ = try store.commitChange(
            action: "测试新增",
            originals: ["lua/demo.lua": .absent],
            updated: ["lua/demo.lua": .present],
            write: false
        )
        _ = try store.restoreLatest()
        XCTAssertFalse(FileManager.default.fileExists(atPath: added.path))
    }

    func testApplyAppearanceSupportsAnyFontWin10AndMissingPresetColorSchemes() throws {
        let dir = try makeTempDir(withFixtures: false)
        defer { try? FileManager.default.removeItem(at: dir) }

        // squirrel.custom.yaml WITHOUT preset_color_schemes:
        let minimalSquirrel = """
        patch:
          style/font_point: 16
        """
        try minimalSquirrel.write(to: dir.appendingPathComponent("squirrel.custom.yaml"), atomically: true, encoding: .utf8)
        try fixtureDefault.write(to: dir.appendingPathComponent("default.custom.yaml"), atomically: true, encoding: .utf8)

        let store = RimeStore(userDir: dir)
        let win10 = SchemeCatalog.scheme(id: "win10")!
        let lines = try store.applyAppearance(
            scheme: "win10",
            layout: .linear,
            font: "Helvetica Neue",
            pageSize: 6,
            style: StyleOverrides(inlinePreedit: true, fontPoint: 17, labelFontPoint: 15),
            definition: win10
        )
        XCTAssertEqual(lines.first, "保存外观")

        let updatedSquirrel = try String(contentsOf: dir.appendingPathComponent("squirrel.custom.yaml"), encoding: .utf8)
        XCTAssertTrue(updatedSquirrel.contains("  preset_color_schemes:"))
        XCTAssertTrue(updatedSquirrel.contains("    win10:"))
        XCTAssertTrue(updatedSquirrel.contains("      candidate_spacing: 18"))
        XCTAssertTrue(updatedSquirrel.contains("  style/font_face: \"Helvetica Neue\""))

        let updatedDefault = try String(contentsOf: dir.appendingPathComponent("default.custom.yaml"), encoding: .utf8)
        XCTAssertEqual(PanelPatcher.parsePageSize(from: updatedDefault), 6)
    }

    func testInstallModelAndNoDoubleRollbackOnDeployFailure() async throws {
        final class StoreMockURLProtocol: URLProtocol, @unchecked Sendable {
            nonisolated(unsafe) static var payload = Data("model-bytes".utf8)
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                let data = Self.payload
                let resp = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Length": "\(data.count)"]
                )!
                client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }

        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StoreMockURLProtocol.self]
        let session = URLSession(configuration: config)

        final class Counter: @unchecked Sendable { var calls = 0 }
        let counter = Counter()
        let store = RimeStore(userDir: dir, deployer: { _ in
            counter.calls += 1
            if counter.calls == 1 {
                throw RimeKitError.deployFailed("deploy boom")
            }
        })

        let payload = StoreMockURLProtocol.payload
        do {
            _ = try await store.installModel(
                from: URL(string: "https://example.invalid/wanxiang.gram")!,
                expectedBytes: Int64(payload.count),
                session: session
            )
            XCTFail("Expected deploy failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("deploy boom"))
        }

        // Deployed once (failed), recovered once (re-deployed) -> exactly 2 calls (no double rollback)
        XCTAssertEqual(counter.calls, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent(WanxiangModelInfo.file).path))
        XCTAssertTrue(store.loadLog().isEmpty)
    }
}
