import XCTest
@testable import RimeKitCore

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class RimeInstallerTests: XCTestCase {
    private func makeMockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    func testIceActionRules() {
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "lua/foo.lua", exists: false), .add)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "lua/foo.lua", exists: true), .replace)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "custom_phrase.txt", exists: true), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "custom_phrase.txt", exists: false), .add)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "squirrel.yaml", exists: true), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "squirrel.custom.yaml", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "default.custom.yaml", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "others/recipes/grammar.recipe.yaml", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "README.md", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "../secret", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "/etc/passwd", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "foo.custom.yaml", exists: false), .skip)
        XCTAssertEqual(RimeInstaller.iceAction(relativePath: "model.gram", exists: false), .skip)
    }

    func testPlaceAndUndoIceFiles() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rime-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let source = root.appendingPathComponent("src", isDirectory: true)
        let dest = root.appendingPathComponent("rime", isDirectory: true)
        let backup = root.appendingPathComponent("backup", isDirectory: true)
        try fm.createDirectory(at: source.appendingPathComponent("lua"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dest.appendingPathComponent("lua"), withIntermediateDirectories: true)

        try "new".write(to: source.appendingPathComponent("lua/foo.lua"), atomically: true, encoding: .utf8)
        try "upstream".write(to: source.appendingPathComponent("custom_phrase.txt"), atomically: true, encoding: .utf8)
        try "schema".write(to: source.appendingPathComponent("rime_ice.schema.yaml"), atomically: true, encoding: .utf8)
        try "nope".write(to: source.appendingPathComponent("squirrel.custom.yaml"), atomically: true, encoding: .utf8)

        try "old".write(to: dest.appendingPathComponent("lua/foo.lua"), atomically: true, encoding: .utf8)
        try "mine".write(to: dest.appendingPathComponent("custom_phrase.txt"), atomically: true, encoding: .utf8)

        let placed = try RimeInstaller.placeIceFiles(source: source, destination: dest, backup: backup)
        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("lua/foo.lua"), encoding: .utf8), "new")
        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("custom_phrase.txt"), encoding: .utf8), "mine")
        XCTAssertFalse(fm.fileExists(atPath: dest.appendingPathComponent("squirrel.custom.yaml").path))
        XCTAssertTrue(placed.replaced.contains("lua/foo.lua"))
        XCTAssertTrue(placed.added.contains("rime_ice.schema.yaml"))

        try RimeInstaller.undoIceFiles(destination: dest, backup: backup, added: placed.added, replaced: placed.replaced)
        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("lua/foo.lua"), encoding: .utf8), "old")
        XCTAssertFalse(fm.fileExists(atPath: dest.appendingPathComponent("rime_ice.schema.yaml").path))
    }

    func testPlaceFailureUndoesPartialChanges() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rime-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let source = root.appendingPathComponent("src", isDirectory: true)
        let dest = root.appendingPathComponent("rime", isDirectory: true)
        let backup = root.appendingPathComponent("backup", isDirectory: true)
        try fm.createDirectory(at: source.appendingPathComponent("lua"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        try "partial".write(to: source.appendingPathComponent("lua/partial.lua"), atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try RimeInstaller.placeIceFiles(source: source, destination: dest, backup: backup)) { error in
            XCTAssertTrue(error.localizedDescription.contains("rime_ice.schema.yaml"))
        }
        XCTAssertFalse(fm.fileExists(atPath: dest.appendingPathComponent("lua/partial.lua").path))
    }

    func testDownloadSizeMismatchRemovesPartialFile() async throws {
        let payload = Data("abcdef".utf8)
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Length": "\(payload.count)"]
            )!
            return (response, payload)
        }

        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rime-dl-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let dest = root.appendingPathComponent("model.gram.partial")

        do {
            try await RimeInstaller.downloadFile(
                from: URL(string: "https://example.invalid/model")!,
                to: dest,
                expectedBytes: Int64(payload.count + 1),
                session: makeMockSession()
            )
            XCTFail("Expected size mismatch error")
        } catch {
            let msg = error.localizedDescription
            XCTAssertTrue(msg.contains("不一致") || msg.contains("不完整"), "Unexpected error: \(msg)")
        }
        XCTAssertFalse(fm.fileExists(atPath: dest.path))
    }

    func testDownloadCancelledRemovesPartialFile() async throws {
        let payload = Data(repeating: 0x41, count: 1024)
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Length": "\(payload.count)"]
            )!
            return (response, payload)
        }

        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rime-dl-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let dest = root.appendingPathComponent("model.gram.partial")

        do {
            try await RimeInstaller.downloadFile(
                from: URL(string: "https://example.invalid/model")!,
                to: dest,
                expectedBytes: Int64(payload.count),
                session: makeMockSession(),
                isCancelled: { true }
            )
            XCTFail("Expected cancellation")
        } catch let error as RimeKitError {
            XCTAssertEqual(error, .cancelled)
        }
        XCTAssertFalse(fm.fileExists(atPath: dest.path))
    }

    func testDownloadAndExtractZipWithTopLevelFolder() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rime-zip-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        // Create a zip containing rime-ice-main/rime_ice.schema.yaml using /usr/bin/ditto -ck
        let staging = root.appendingPathComponent("staging/rime-ice-main", isDirectory: true)
        try fm.createDirectory(at: staging.appendingPathComponent("lua"), withIntermediateDirectories: true)
        try "schema: rime_ice\n".write(to: staging.appendingPathComponent("rime_ice.schema.yaml"), atomically: true, encoding: .utf8)
        try "return {}".write(to: staging.appendingPathComponent("lua/test.lua"), atomically: true, encoding: .utf8)

        let zipPath = root.appendingPathComponent("main.zip")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        proc.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", staging.path, zipPath.path]
        try proc.run()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)

        let zipData = try Data(contentsOf: zipPath)
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Length": "\(zipData.count)"]
            )!
            return (response, zipData)
        }

        let extractDir = root.appendingPathComponent("extracted", isDirectory: true)
        let resolvedRoot = try await RimeInstaller.downloadAndExtractIce(
            from: URL(string: "https://example.invalid/main.zip")!,
            to: extractDir,
            session: makeMockSession()
        )
        XCTAssertEqual(resolvedRoot.lastPathComponent, "rime-ice-main")
        XCTAssertTrue(fm.fileExists(atPath: resolvedRoot.appendingPathComponent("rime_ice.schema.yaml").path))
        XCTAssertTrue(fm.fileExists(atPath: resolvedRoot.appendingPathComponent("lua/test.lua").path))
    }
}
