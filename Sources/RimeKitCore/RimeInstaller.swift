import Foundation

public enum IceFileAction: String, Equatable, Sendable { case add, replace, skip }

public struct PlacedIceFiles: Equatable, Sendable {
    public let added, replaced: [String]
    public init(added: [String], replaced: [String]) { self.added = added; self.replaced = replaced }
}

public struct DownloadProgress: Equatable, Sendable {
    public let phase: String
    public let receivedBytes, totalBytes: Int64
    public var fraction: Double { totalBytes > 0 ? min(1.0, Double(receivedBytes) / Double(totalBytes)) : 0 }
    public init(phase: String, receivedBytes: Int64, totalBytes: Int64) {
        self.phase = phase; self.receivedBytes = receivedBytes; self.totalBytes = totalBytes
    }
}

public enum RimeInstaller {
    private static let skipDirs: Set<String> = [".git", ".github", "others", "build"]
    private static let skipNames: Set<String> = [".gitignore", "LICENSE", "README.md", "AGENTS.md"]
    private static let keepIfPresent: Set<String> = ["custom_phrase.txt", "squirrel.yaml", "weasel.yaml"]
    private static let neverOverwrite: Set<String> = [
        "squirrel.custom.yaml", "weasel.custom.yaml", "default.custom.yaml",
        "rime_ice.custom.yaml", "user.yaml", "installation.yaml",
    ]

    public static func iceAction(relativePath: String, exists: Bool) -> IceFileAction {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/"),
              !relativePath.contains("\\"), !relativePath.contains("\0") else { return .skip }
        let parts = relativePath.split(separator: "/").map(String.init)
        guard let name = parts.last,
              !parts.contains(where: { $0 == "." || $0 == ".." || skipDirs.contains($0) }),
              !skipNames.contains(name), !neverOverwrite.contains(name),
              !name.hasSuffix(".custom.yaml"), !name.hasSuffix(".gram") else { return .skip }
        if keepIfPresent.contains(name) { return exists ? .skip : .add }
        return exists ? .replace : .add
    }

    public static func placeIceFiles(source: URL, destination: URL, backup: URL) throws -> PlacedIceFiles {
        let fm = FileManager.default
        let resolvedSource = source.resolvingSymlinksInPath()
        let resolvedDest = destination.resolvingSymlinksInPath()
        let srcPrefix = resolvedSource.path.hasSuffix("/") ? resolvedSource.path : resolvedSource.path + "/"
        let dstPrefix = resolvedDest.path.hasSuffix("/") ? resolvedDest.path : resolvedDest.path + "/"
        var added: [String] = [], replaced: [String] = []

        do {
            guard let en = fm.enumerator(at: resolvedSource, includingPropertiesForKeys: [.isRegularFileKey], options: []) else {
                throw RimeKitError.installFailed("无法读取雾凇方案目录")
            }
            var files: [(String, URL)] = []
            for case let url as URL in en {
                guard (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else { continue }
                let resolved = url.resolvingSymlinksInPath()
                if resolved.path.hasPrefix(srcPrefix) { files.append((String(resolved.path.dropFirst(srcPrefix.count)), resolved)) }
            }
            files.sort { $0.0 < $1.0 }

            for (rel, srcURL) in files {
                let target = resolvedDest.appendingPathComponent(rel).standardizedFileURL
                guard target.path.hasPrefix(dstPrefix) else { throw RimeKitError.installFailed("拒绝写出目录") }
                var isDir: ObjCBool = false
                let exists = fm.fileExists(atPath: target.path, isDirectory: &isDir) && !isDir.boolValue
                let action = iceAction(relativePath: rel, exists: exists)
                if action == .skip { continue }
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                if action == .replace {
                    let saved = backup.appendingPathComponent(rel)
                    try fm.createDirectory(at: saved.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: saved.path) { try fm.removeItem(at: saved) }
                    try fm.copyItem(at: target, to: saved)
                    replaced.append(rel)
                    try fm.removeItem(at: target)
                } else {
                    added.append(rel)
                }
                try fm.copyItem(at: srcURL, to: target)
            }
            var isDir: ObjCBool = false
            let mark = resolvedDest.appendingPathComponent(RimeIceInfo.schemaMark).path
            guard fm.fileExists(atPath: mark, isDirectory: &isDir), !isDir.boolValue else {
                throw RimeKitError.installFailed("下载的雾凇方案里没有 \(RimeIceInfo.schemaMark)")
            }
        } catch {
            do { try undoIceFiles(destination: destination, backup: backup, added: added, replaced: replaced) }
            catch let recErr { throw RimeKitError.recoveryFailed("雾凇文件恢复失败：\(recErr.localizedDescription)") }
            throw error
        }
        return PlacedIceFiles(added: added, replaced: replaced)
    }

    public static func undoIceFiles(destination: URL, backup: URL, added: [String], replaced: [String]) throws {
        let fm = FileManager.default
        for rel in added {
            let t = destination.appendingPathComponent(rel)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: t.path, isDirectory: &isDir), !isDir.boolValue { try fm.removeItem(at: t) }
        }
        for rel in replaced {
            let t = destination.appendingPathComponent(rel)
            if fm.fileExists(atPath: t.path) { try fm.removeItem(at: t) }
            try fm.createDirectory(at: t.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: backup.appendingPathComponent(rel), to: t)
        }
    }

    public static func downloadAndExtractIce(
        from url: URL = URL(string: RimeIceInfo.zipURL)!,
        to extractDir: URL,
        session: URLSession = .shared,
        progress: (@Sendable (Int64, Int64) -> Void)? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
        let zipFile = extractDir.deletingLastPathComponent().appendingPathComponent("rime-ice-\(UUID().uuidString).zip.partial")
        defer { try? fm.removeItem(at: zipFile) }
        try await downloadFile(from: url, to: zipFile, expectedBytes: nil, session: session, progress: progress, isCancelled: isCancelled)
        if isCancelled?() == true || Task.isCancelled { throw RimeKitError.cancelled }
        try extractZipWithDitto(zipFile: zipFile, destination: extractDir)
        if isCancelled?() == true || Task.isCancelled { throw RimeKitError.cancelled }
        return resolveExtractedRoot(in: extractDir)
    }

    public static func extractZipWithDitto(zipFile: URL, destination: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-xk", zipFile.path, destination.path]
        let errPipe = Pipe(); p.standardError = errPipe; p.standardOutput = Pipe()
        try p.run(); p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            let detail = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw RimeKitError.installFailed(detail.isEmpty ? "雾凇方案解压失败" : detail)
        }
    }

    public static func resolveExtractedRoot(in extractDir: URL) -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: extractDir.appendingPathComponent(RimeIceInfo.schemaMark).path) { return extractDir }
        guard let entries = try? fm.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return extractDir }
        if let found = entries.first(where: { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true && fm.fileExists(atPath: $0.appendingPathComponent(RimeIceInfo.schemaMark).path) }) { return found }
        if entries.count == 1, (try? entries[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { return entries[0] }
        return extractDir
    }

    public static func downloadFile(
        from url: URL, to destination: URL, expectedBytes: Int64?, session: URLSession = .shared,
        progress: (@Sendable (Int64, Int64) -> Void)? = nil, isCancelled: (@Sendable () -> Bool)? = nil
    ) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if isCancelled?() == true || Task.isCancelled { try? fm.removeItem(at: destination); throw RimeKitError.cancelled }

        let delegate = StreamingDownloadDelegate(destination: destination, expectedBytes: expectedBytes, progress: progress, isCancelled: isCancelled)
        let cfg = session.configuration.copy() as? URLSessionConfiguration ?? .ephemeral
        cfg.timeoutIntervalForRequest = 60
        let ds = URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.setValue("rime-kit", forHTTPHeaderField: "User-Agent")
        let task = ds.dataTask(with: req)
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { delegate.start(task: task, continuation: $0) }
            } onCancel: { delegate.cancelExternal() }
            ds.finishTasksAndInvalidate()
        } catch {
            ds.invalidateAndCancel()
            try? fm.removeItem(at: destination)
            throw error
        }
    }
}

private final class StreamingDownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let destination: URL
    private let expectedBytes: Int64?
    private let progress: (@Sendable (Int64, Int64) -> Void)?
    private let isCancelled: (@Sendable () -> Bool)?
    private var fileHandle: FileHandle?
    private var totalBytes: Int64 = 0, receivedBytes: Int64 = 0
    private var continuation: CheckedContinuation<Void, Error>?
    private var task: URLSessionDataTask?
    private var failureError: Error?
    private var finished = false

    init(destination: URL, expectedBytes: Int64?, progress: (@Sendable (Int64, Int64) -> Void)?, isCancelled: (@Sendable () -> Bool)?) {
        self.destination = destination; self.expectedBytes = expectedBytes; self.progress = progress; self.isCancelled = isCancelled
    }

    func start(task: URLSessionDataTask, continuation: CheckedContinuation<Void, Error>) {
        lock.lock(); self.task = task; self.continuation = continuation
        let cancelled = (isCancelled?() == true) || Task.isCancelled; lock.unlock()
        if cancelled { finish(with: .failure(RimeKitError.cancelled)) } else { task.resume() }
    }

    func cancelExternal() {
        lock.lock(); if failureError == nil { failureError = RimeKitError.cancelled }; let t = task; lock.unlock(); t?.cancel()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if isCancelled?() == true { setFailure(RimeKitError.cancelled); return completionHandler(.cancel) }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { setFailure(RimeKitError.installFailed("下载失败：HTTP \(http.statusCode)")); return completionHandler(.cancel) }
        let cl = response.expectedContentLength
        if let exp = expectedBytes, exp > 0, cl > 0, cl != exp { setFailure(RimeKitError.installFailed("模型大小和配方不一致：\(cl)")); return completionHandler(.cancel) }
        do {
            FileManager.default.createFile(atPath: destination.path, contents: nil)
            let h = try FileHandle(forWritingTo: destination)
            lock.lock(); fileHandle = h; totalBytes = cl > 0 ? cl : (expectedBytes ?? 0); lock.unlock()
            completionHandler(.allow)
        } catch { setFailure(RimeKitError.ioFailed("无法创建临时文件：\(error.localizedDescription)")); completionHandler(.cancel) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if isCancelled?() == true { setFailure(RimeKitError.cancelled); dataTask.cancel(); return }
        lock.lock(); let h = fileHandle; lock.unlock()
        guard let h else { return }
        do {
            try h.write(contentsOf: data)
            lock.lock(); receivedBytes += Int64(data.count); let (r, t) = (receivedBytes, totalBytes); lock.unlock()
            progress?(r, t)
        } catch { setFailure(RimeKitError.ioFailed("写入下载数据失败：\(error.localizedDescription)")); dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let (h, preset, rec) = (fileHandle, failureError, receivedBytes); fileHandle = nil; lock.unlock()
        try? h?.close()
        if let preset { return finish(with: .failure(preset)) }
        if let error {
            let ns = error as NSError
            return finish(with: .failure(ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled ? RimeKitError.cancelled : RimeKitError.installFailed("下载失败：\(error.localizedDescription)")))
        }
        if isCancelled?() == true { return finish(with: .failure(RimeKitError.cancelled)) }
        if let exp = expectedBytes, exp > 0, rec != exp { return finish(with: .failure(RimeKitError.installFailed("下载不完整：\(rec)"))) }
        finish(with: .success(()))
    }

    private func setFailure(_ err: Error) { lock.lock(); if failureError == nil { failureError = err }; lock.unlock() }
    private func finish(with result: Result<Void, Error>) {
        lock.lock(); guard !finished else { lock.unlock(); return }; finished = true; let c = continuation; continuation = nil; task = nil; lock.unlock()
        c?.resume(with: result)
    }
}
