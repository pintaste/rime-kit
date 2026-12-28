import Foundation

public struct LogEntry: Codable, Equatable, Sendable {
    public let id: String?
    public let action: String
    public var lines: [String]
    public init(id: String?, action: String, lines: [String]) { self.id = id; self.action = action; self.lines = lines }
}

public struct BackupManifest: Codable, Equatable, Sendable {
    public let id, action: String
    public let files, added: [String]
    public init(id: String, action: String, files: [String], added: [String]) { self.id = id; self.action = action; self.files = files; self.added = added }
}

public struct ConfigFiles: Equatable, Sendable {
    public let squirrelYaml, defaultYaml, rimeIceYaml: String?
    public init(squirrelYaml: String?, defaultYaml: String?, rimeIceYaml: String?) { self.squirrelYaml = squirrelYaml; self.defaultYaml = defaultYaml; self.rimeIceYaml = rimeIceYaml }
}

public enum FileSnapshot: Equatable, Sendable { case absent, data(Data), present }

public final class RimeStore: @unchecked Sendable {
    public typealias Deployer = @Sendable (URL) throws -> Void

    public static let squirrelAppPath = "/Library/Input Methods/Squirrel.app"
    public static let rimeDeployerPath = "/Library/Input Methods/Squirrel.app/Contents/MacOS/rime_deployer"
    public static let squirrelBinaryPath = "/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel"
    public static let sharedSupportPath = "/Library/Input Methods/Squirrel.app/Contents/SharedSupport"

    public let userDir: URL
    public let isExampleMode: Bool
    public let exampleFixturesDir: URL?
    public let backupStoreDir: URL

    private let isLiveHomeRime: Bool
    private let deployer: Deployer?
    private let writeLock = NSLock()
    private static let stampFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmmss"; return f
    }()

    public static var liveHomeRimeDir: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Rime", isDirectory: true).standardizedFileURL }
    public static var liveBackupStoreDir: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/rime-kit/backups", isDirectory: true).standardizedFileURL }
    public var isSquirrelInstalled: Bool { FileManager.default.fileExists(atPath: Self.squirrelAppPath) }
    public var missingConfigFiles: [String] { ["squirrel.custom.yaml", "default.custom.yaml"].filter { !Self.isFile(userDir.appendingPathComponent($0)) } }

    private static func isFile(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && !isDir.boolValue
    }

    private static func isDir(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    public static func resolveUserDir(environment: [String: String] = ProcessInfo.processInfo.environment, homeDir: URL = FileManager.default.homeDirectoryForCurrentUser, exampleFixturesDir: URL? = nil) throws -> (url: URL, isExampleMode: Bool, isLiveHomeRime: Bool) {
        let homeRime = homeDir.appendingPathComponent("Library/Rime", isDirectory: true).standardizedFileURL
        let resolvedHome = homeRime.resolvingSymlinksInPath()
        let resolvedFixtures = exampleFixturesDir?.resolvingSymlinksInPath()

        if let rawEnv = environment["RIME_USER_DIR"], !rawEnv.isEmpty {
            let envURL = URL(fileURLWithPath: rawEnv).standardizedFileURL
            guard isDir(envURL) else { throw RimeKitError.invalidInput("RIME_USER_DIR 不是目录") }
            let resolvedEnv = envURL.resolvingSymlinksInPath()
            return (resolvedEnv, resolvedFixtures != nil && resolvedEnv == resolvedFixtures, resolvedEnv == resolvedHome)
        }
        if isDir(homeRime) { return (resolvedHome, false, true) }
        if let f = resolvedFixtures, isDir(f) { return (f, true, false) }
        return (resolvedHome, true, false)
    }

    public init(exampleFixturesDir: URL? = nil, environment: [String: String] = ProcessInfo.processInfo.environment, homeDir: URL = FileManager.default.homeDirectoryForCurrentUser, deployer: Deployer? = nil) throws {
        self.exampleFixturesDir = exampleFixturesDir; self.deployer = deployer
        let r = try Self.resolveUserDir(environment: environment, homeDir: homeDir, exampleFixturesDir: exampleFixturesDir)
        self.userDir = r.url; self.isExampleMode = r.isExampleMode; self.isLiveHomeRime = r.isLiveHomeRime
        self.backupStoreDir = r.isLiveHomeRime
            ? homeDir.appendingPathComponent("Library/Application Support/rime-kit/backups", isDirectory: true).standardizedFileURL
            : r.url.appendingPathComponent(".rime-kit-backup", isDirectory: true).standardizedFileURL
    }

    public init(userDir: URL, isExampleMode: Bool = false, exampleFixturesDir: URL? = nil, backupStoreDir: URL? = nil, isLiveHomeRime: Bool = false, deployer: Deployer? = nil) {
        let resolved = userDir.resolvingSymlinksInPath()
        self.userDir = resolved; self.isExampleMode = isExampleMode; self.exampleFixturesDir = exampleFixturesDir
        self.isLiveHomeRime = isLiveHomeRime; self.deployer = deployer
        self.backupStoreDir = backupStoreDir ?? resolved.appendingPathComponent(".rime-kit-backup", isDirectory: true).standardizedFileURL
    }

    // MARK: - Reading

    public func readConfigFiles() -> ConfigFiles {
        ConfigFiles(squirrelYaml: try? readConfigIfExists("squirrel.custom.yaml"), defaultYaml: try? readConfigIfExists("default.custom.yaml"), rimeIceYaml: try? readConfigIfExists("rime_ice.custom.yaml"))
    }

    public func presetStatus() -> PresetStatus {
        let parsed = PresetPatcher.presetStatus(files: [
            "default.custom.yaml": (try? readConfigIfExists("default.custom.yaml")) ?? "",
            "rime_ice.custom.yaml": (try? readConfigIfExists("rime_ice.custom.yaml")) ?? "",
        ])
        return PresetStatus(
            ice: parsed.ice, wanxiang: parsed.wanxiang,
            iceFiles: Self.isFile(userDir.appendingPathComponent(RimeIceInfo.schemaMark)),
            modelFile: Self.isFile(userDir.appendingPathComponent(WanxiangModelInfo.file)),
            isExampleMode: isExampleMode, isSquirrelInstalled: isSquirrelInstalled, missingConfigFiles: missingConfigFiles
        )
    }

    public func loadLog() -> [LogEntry] {
        guard let data = try? Data(contentsOf: backupStoreDir.appendingPathComponent("log.json")),
              let entries = try? JSONDecoder().decode([LogEntry].self, from: data) else { return [] }
        return entries
    }

    public func saveLog(_ entries: [LogEntry]) throws {
        try FileManager.default.createDirectory(at: backupStoreDir, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted]
        var data = try enc.encode(Array(entries.suffix(40)))
        data.append(contentsOf: "\n".utf8)
        try Self.atomicWrite(data: data, to: backupStoreDir.appendingPathComponent("log.json"))
    }

    // MARK: - Appearance & Presets

    public func applyAppearance(scheme: String, darkScheme: String? = nil, layout: CandidateLayout, font: String, pageSize: Int, style: StyleOverrides = StyleOverrides(), definition: ColorSchemeDefinition? = nil, darkDefinition: ColorSchemeDefinition? = nil, rawDefinition: [String: String]? = nil) throws -> [String] {
        guard PanelPatcher.isASCIIIdent(scheme[...]) else { throw RimeKitError.invalidInput("皮肤 id 无效") }
        if let darkScheme {
            guard PanelPatcher.isASCIIIdent(darkScheme[...]) else { throw RimeKitError.invalidInput("深色皮肤 id 无效") }
        }
        let trimmedFont = font.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFont.isEmpty, font.count <= 128, !font.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) }) else {
            throw RimeKitError.invalidInput("字体名称无效")
        }
        guard (1...9).contains(pageSize) else { throw RimeKitError.invalidInput("候选数要在 1 到 9") }
        if let fp = style.fontPoint, !(8...32).contains(fp) { throw RimeKitError.invalidInput("字号超出范围") }
        if let lfp = style.labelFontPoint, !(8...32).contains(lfp) { throw RimeKitError.invalidInput("字号超出范围") }

        return try withWriteLock {
            try assertWritable()
            let original = try readRequiredConfig("squirrel.custom.yaml")
            let menuOriginal = try readRequiredConfig("default.custom.yaml")
            if let rawDef = rawDefinition { _ = try PanelPatcher.cleanDefinition(scheme: scheme, definition: rawDef) }
            let existingIDs = PanelPatcher.schemeIDs(in: original)
            if !existingIDs.contains(scheme), definition == nil, rawDefinition == nil {
                throw RimeKitError.invalidInput("皮肤不在配置里，也没有可写入的定义")
            }
            if let darkScheme, darkScheme != scheme, !existingIDs.contains(darkScheme), darkDefinition == nil, (definition == nil || SchemeCatalog.scheme(id: darkScheme) == nil) {
                throw RimeKitError.invalidInput("深色皮肤不在配置里，也没有可写入的定义")
            }
            let updated = try PanelPatcher.applyPatch(yaml: original, selection: PatchSelection(scheme: scheme, darkScheme: darkScheme, layout: layout, font: font, style: style, definition: definition, darkDefinition: darkDefinition, rawDefinition: rawDefinition))
            let menuUpdated = try PanelPatcher.applyMenu(yaml: menuOriginal, pageSize: pageSize)
            return try commitChangeUnlocked(
                action: "保存外观",
                originals: ["squirrel.custom.yaml": .data(Data(original.utf8)), "default.custom.yaml": .data(Data(menuOriginal.utf8))],
                updated: ["squirrel.custom.yaml": .data(Data(updated.utf8)), "default.custom.yaml": .data(Data(menuUpdated.utf8))],
                write: true
            )
        }
    }

    public func applyPreset(ice: Bool? = nil, wanxiang: Bool? = nil) throws -> [String] {
        try withWriteLock {
            try assertWritable()
            let wanted = (ice != nil ? ["default.custom.yaml"] : []) + (wanxiang != nil ? ["rime_ice.custom.yaml"] : [])
            guard !wanted.isEmpty else { throw RimeKitError.invalidInput("没有要写入的预设") }
            var files: [String: String] = [:]
            for name in wanted { files[name] = try readRequiredConfig(name) }
            var updated = (ice != nil || wanxiang == true) ? try PresetPatcher.applyPresets(files: files, ice: ice, wanxiang: wanxiang == true) : files
            if wanxiang == false {
                guard let baselineText = String(data: try presetBefore(actionSubstring: "启用万象语法模型", name: "rime_ice.custom.yaml"), encoding: .utf8) else {
                    throw RimeKitError.ioFailed("备份文件编码无效")
                }
                updated["rime_ice.custom.yaml"] = baselineText
            }
            let parts = [ice == true ? "启用雾凇拼音" : (ice == false ? "停用雾凇拼音" : nil), wanxiang == true ? "启用万象语法模型" : (wanxiang == false ? "停用万象语法模型" : nil)].compactMap { $0 }
            let before = Dictionary(uniqueKeysWithValues: wanted.map { ($0, FileSnapshot.data(Data((files[$0] ?? "").utf8))) })
            let after = Dictionary(uniqueKeysWithValues: wanted.map { ($0, FileSnapshot.data(Data((updated[$0] ?? "").utf8))) })
            let enabling = wanxiang == true && before["rime_ice.custom.yaml"] != after["rime_ice.custom.yaml"]
            let lines = try commitChangeUnlocked(action: parts.joined(separator: "、"), originals: before, updated: after, write: true)
            if enabling, case .data(let d) = before["rime_ice.custom.yaml"] { try savePresetBaseline(name: "rime_ice.custom.yaml", data: d) }
            return lines
        }
    }

    public func restoreLatest() throws -> [String] {
        try withWriteLock {
            try assertWritable()
            guard let stamp = loadLog().reversed().first(where: { $0.id != nil })?.id else { throw RimeKitError.invalidInput("没有可还原的备份") }
            let folder = backupStoreDir.appendingPathComponent(stamp, isDirectory: true)
            let manifest = try JSONDecoder().decode(BackupManifest.self, from: try Data(contentsOf: folder.appendingPathComponent("manifest.json")))
            var previous: [String: FileSnapshot] = [:]
            for name in manifest.files { previous[name] = .data(try Data(contentsOf: try safePath(in: folder, name: name))) }
            for name in manifest.added { previous[name] = .absent }
            guard !previous.isEmpty else { throw RimeKitError.invalidInput("这份备份没有记录文件") }
            var current: [String: FileSnapshot] = [:]
            for name in previous.keys {
                let p = try safePath(in: userDir, name: name)
                current[name] = Self.isFile(p) ? .data(try Data(contentsOf: p)) : .absent
            }
            if current == previous { return ["撤回上次写入", "已经是上次写入的内容"] }
            return try commitChangeUnlocked(action: "撤回上次写入", originals: current, updated: previous, write: true)
        }
    }

    // MARK: - Installers

    public func installIce(from url: URL = URL(string: RimeIceInfo.zipURL)!, session: URLSession = .shared, progress: (@Sendable (DownloadProgress) -> Void)? = nil, isCancelled: (@Sendable () -> Bool)? = nil) async throws -> [String] {
        try assertWritable()
        let fm = FileManager.default
        if Self.isFile(userDir.appendingPathComponent(RimeIceInfo.schemaMark)) { throw RimeKitError.installFailed("雾凇方案已经在，不用再装") }
        progress?(DownloadProgress(phase: "正在下载雾凇方案…", receivedBytes: 0, totalBytes: 0))

        let scratch = fm.temporaryDirectory.appendingPathComponent("rime-ice-\(UUID().uuidString)", isDirectory: true)
        let backup = fm.temporaryDirectory.appendingPathComponent("rime-ice-backup-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        try fm.createDirectory(at: backup, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch); try? fm.removeItem(at: backup) }

        var placed = PlacedIceFiles(added: [], replaced: []), createdCustom = false, enteredCommit = false
        let customURL = userDir.appendingPathComponent("default.custom.yaml")
        do {
            let root = try await RimeInstaller.downloadAndExtractIce(from: url, to: scratch.appendingPathComponent("extract", isDirectory: true), session: session, progress: { progress?(DownloadProgress(phase: "正在下载雾凇方案…", receivedBytes: $0, totalBytes: $1)) }, isCancelled: isCancelled)
            progress?(DownloadProgress(phase: "正在写入雾凇方案…", receivedBytes: 0, totalBytes: 0))
            placed = try RimeInstaller.placeIceFiles(source: root, destination: userDir, backup: backup)
            createdCustom = !Self.isFile(customURL)
            if createdCustom { try Self.atomicWrite(data: Data("patch:\n  schema_list:\n".utf8), to: customURL) }
            let menuBefore = try readRequiredConfig("default.custom.yaml")
            let menuAfter = try PresetPatcher.enableSchema(yaml: menuBefore, schemaId: RimeIceInfo.id)
            var originals: [String: FileSnapshot] = ["default.custom.yaml": createdCustom ? .absent : .data(Data(menuBefore.utf8))]
            for name in placed.replaced { originals[name] = .data(try Data(contentsOf: backup.appendingPathComponent(name))) }
            for name in placed.added { originals[name] = .absent }
            var updated: [String: FileSnapshot] = ["default.custom.yaml": .data(Data(menuAfter.utf8))]
            for name in placed.added + placed.replaced { updated[name] = .present }
            try Self.atomicWrite(data: Data(menuAfter.utf8), to: customURL)
            progress?(DownloadProgress(phase: "正在部署…", receivedBytes: 0, totalBytes: 0))
            enteredCommit = true
            return try withWriteLock { try commitChangeUnlocked(action: "安装雾凇拼音", originals: originals, updated: updated, write: false) }
        } catch {
            if !enteredCommit {
                do {
                    try RimeInstaller.undoIceFiles(destination: userDir, backup: backup, added: placed.added, replaced: placed.replaced)
                    if createdCustom, fm.fileExists(atPath: customURL.path) { try fm.removeItem(at: customURL) }
                } catch let recErr { throw RimeKitError.recoveryFailed("雾凇方案恢复失败：\(recErr.localizedDescription)") }
            }
            throw error
        }
    }

    public func installModel(from url: URL = URL(string: WanxiangModelInfo.url)!, expectedBytes: Int64 = WanxiangModelInfo.expectedBytes, session: URLSession = .shared, progress: (@Sendable (DownloadProgress) -> Void)? = nil, isCancelled: (@Sendable () -> Bool)? = nil) async throws -> [String] {
        try assertWritable()
        let fm = FileManager.default
        let dest = userDir.appendingPathComponent(WanxiangModelInfo.file)
        if Self.isFile(dest) { throw RimeKitError.installFailed("万象模型已经在，不用再下载") }
        let partial = userDir.appendingPathComponent(".\(WanxiangModelInfo.file).\(UUID().uuidString).partial")
        progress?(DownloadProgress(phase: "正在下载万象语法模型…", receivedBytes: 0, totalBytes: expectedBytes))
        do {
            try await RimeInstaller.downloadFile(from: url, to: partial, expectedBytes: expectedBytes, session: session, progress: { progress?(DownloadProgress(phase: "正在下载万象语法模型…", receivedBytes: $0, totalBytes: $1)) }, isCancelled: isCancelled)
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.moveItem(at: partial, to: dest)
        } catch { try? fm.removeItem(at: partial); throw error }

        let customURL = userDir.appendingPathComponent("rime_ice.custom.yaml")
        let created = !Self.isFile(customURL)
        let beforeData = created ? Data("patch:\n".utf8) : (try Data(contentsOf: customURL))
        var enteredCommit = false
        do {
            if created { try Self.atomicWrite(data: beforeData, to: customURL) }
            let updatedData = Data((try PresetPatcher.applyGrammar(yaml: String(decoding: beforeData, as: UTF8.self))).utf8)
            try Self.atomicWrite(data: updatedData, to: customURL)
            progress?(DownloadProgress(phase: "正在部署…", receivedBytes: expectedBytes, totalBytes: expectedBytes))
            enteredCommit = true
            let lines = try withWriteLock {
                try commitChangeUnlocked(
                    action: "安装万象语法模型",
                    originals: [WanxiangModelInfo.file: .absent, "rime_ice.custom.yaml": created ? .absent : .data(beforeData)],
                    updated: [WanxiangModelInfo.file: .present, "rime_ice.custom.yaml": .data(updatedData)],
                    write: false
                )
            }
            try savePresetBaseline(name: "rime_ice.custom.yaml", data: beforeData)
            return lines
        } catch {
            if !enteredCommit { try? fm.removeItem(at: dest); if created { try? fm.removeItem(at: customURL) } }
            throw error
        }
    }

    // MARK: - Commit, Deploy, Diff & Atomic Write

    public func commitChange(action: String, originals: [String: FileSnapshot], updated: [String: FileSnapshot], write: Bool = true) throws -> [String] {
        try withWriteLock { try commitChangeUnlocked(action: action, originals: originals, updated: updated, write: write) }
    }

    public func deployLive() throws {
        if let deployer { try deployer(userDir); return }
        guard isLiveHomeRime else { return }

        let buildErr = try runProcess(Self.rimeDeployerPath, args: ["--build", userDir.path, Self.sharedSupportPath], envExtra: ["GLOG_logtostderr": "1"])
        if let errText = buildErr {
            let notes = errText.split(separator: "\n").compactMap { line -> String? in
                guard let f = line.first, f == "W" || f == "E", let r = line.range(of: "] ") else { return nil }
                return String(line[r.upperBound...])
            }
            let detail = notes.suffix(4).joined(separator: "；")
            throw RimeKitError.deployFailed("重新部署失败：\(detail.isEmpty ? "鼠须管没有说明原因" : detail)")
        }
        if let reloadErr = try runProcess(Self.squirrelBinaryPath, args: ["--reload"], envExtra: [:]) {
            let trimmed = reloadErr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw RimeKitError.deployFailed(trimmed.isEmpty ? "重新部署后没有刷新" : trimmed)
        }
    }

    private func runProcess(_ path: String, args: [String], envExtra: [String: String]) throws -> String? {
        let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        if !envExtra.isEmpty { var e = ProcessInfo.processInfo.environment; envExtra.forEach { e[$0] = $1 }; p.environment = e }
        let err = Pipe(); p.standardError = err; p.standardOutput = Pipe()
        try p.run(); p.waitUntilExit()
        return p.terminationStatus == 0 ? nil : (String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
    }

    public static func diffLines(name: String, before: FileSnapshot, after: FileSnapshot) -> [String] {
        if before == after { return ["\(name)：没有变化"] }
        if case .absent = before { return ["\(name)：新增"] }
        if case .absent = after { return ["\(name)：删除"] }
        guard case .data(let oldData) = before, case .data(let newData) = after else { return ["\(name)：已更新"] }
        func lines(_ d: Data) -> [String] {
            let s = String(decoding: d, as: UTF8.self)
            guard !s.isEmpty else { return [] }
            var l = s.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            if l.last == "" { l.removeLast() }
            return l
        }
        let diff = lines(newData).difference(from: lines(oldData))
        return [name] + diff.map { change in
            switch change {
            case .remove(_, let e, _): "-\(e)"
            case .insert(_, let e, _): "+\(e)"
            }
        }
    }

    public static func atomicWrite(data: Data, to path: URL) throws {
        let fm = FileManager.default
        let dir = path.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let perms = ((try? fm.attributesOfItem(atPath: path.path)[.posixPermissions] as? NSNumber)?.intValue ?? 0o600) & 0o777
        let tmp = dir.appendingPathComponent(".\(path.lastPathComponent).\(UUID().uuidString).tmp")
        do {
            try data.write(to: tmp, options: [])
            try fm.setAttributes([.posixPermissions: perms], ofItemAtPath: tmp.path)
            if let h = try? FileHandle(forUpdating: tmp) { try? h.synchronize(); try? h.close() }
            if fm.fileExists(atPath: path.path) { _ = try fm.replaceItemAt(path, withItemAt: tmp) }
            else { try fm.moveItem(at: tmp, to: path) }
        } catch {
            try? fm.removeItem(at: tmp)
            throw RimeKitError.ioFailed("写入 \(path.lastPathComponent) 失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Private helpers

    private func withWriteLock<T>(_ body: () throws -> T) throws -> T { writeLock.lock(); defer { writeLock.unlock() }; return try body() }
    private func assertWritable() throws { if isExampleMode { throw RimeKitError.readOnlyExampleMode("没有找到 ~/Library/Rime。当前是仓库里的示例，不会写入。") } }

    private func readConfigIfExists(_ name: String) throws -> String? {
        let p = try safePath(in: userDir, name: name)
        return Self.isFile(p) ? try String(contentsOf: p, encoding: .utf8) : nil
    }

    private func readRequiredConfig(_ name: String) throws -> String {
        guard let text = try readConfigIfExists(name) else { throw RimeKitError.missingConfig("还没有 \(name)。先打开一次鼠须管，让它生成这份文件。") }
        return text
    }

    private func safePath(in root: URL, name: String) throws -> URL {
        let base = root.resolvingSymlinksInPath()
        let dest = base.appendingPathComponent(name).standardizedFileURL
        let prefix = base.path.hasSuffix("/") ? base.path : base.path + "/"
        guard dest.path.hasPrefix(prefix) else { throw RimeKitError.ioFailed("拒绝写出目录") }
        return dest
    }

    private func recordChange(action: String, originals: [String: FileSnapshot], updated: [String: FileSnapshot]) throws -> [String] {
        var seen = Set<String>()
        let changedNames = (originals.keys.sorted() + updated.keys.sorted()).filter { seen.insert($0).inserted && (originals[$0] ?? .absent) != (updated[$0] ?? .absent) }
        var lines = [action], stamp: String? = nil

        if !changedNames.isEmpty {
            let now = Date()
            let micros = max(0, Int((now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1.0)) * 1_000_000))
            let id = String(format: "%@-%06d", Self.stampFormatter.string(from: now), micros)
            stamp = id
            let folder = backupStoreDir.appendingPathComponent(id, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var files: [String] = [], added: [String] = []
            for name in changedNames {
                if case .data(let d) = originals[name] ?? .absent {
                    let target = try safePath(in: folder, name: name)
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try d.write(to: target); files.append(name)
                } else { added.append(name) }
            }
            var manifestData = try JSONEncoder().encode(BackupManifest(id: id, action: action, files: files, added: added))
            manifestData.append(contentsOf: "\n".utf8)
            try manifestData.write(to: folder.appendingPathComponent("manifest.json"))
            lines.append("备份 \(id)")
            for name in changedNames { lines.append(contentsOf: Self.diffLines(name: name, before: originals[name] ?? .absent, after: updated[name] ?? .absent)) }
        } else {
            lines.append("已经是这样，没有写入")
        }

        var entries = loadLog()
        entries.append(LogEntry(id: stamp, action: action, lines: lines))
        try saveLog(entries)
        return lines
    }

    private func writeFiles(_ files: [String: FileSnapshot]) throws {
        let fm = FileManager.default
        for (name, snap) in files {
            let target = try safePath(in: userDir, name: name)
            switch snap {
            case .absent: if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            case .present: continue
            case .data(let d): try Self.atomicWrite(data: d, to: target)
            }
        }
    }

    private func commitChangeUnlocked(action: String, originals: [String: FileSnapshot], updated: [String: FileSnapshot], write: Bool) throws -> [String] {
        var lines = try recordChange(action: action, originals: originals, updated: updated)
        let changed = updated.filter { (originals[$0.key] ?? .absent) != $0.value }
        if changed.isEmpty { return lines }
        let previous = Dictionary(uniqueKeysWithValues: changed.keys.map { ($0, originals[$0] ?? .absent) })
        do {
            if write { try writeFiles(changed) }
            try deployLive()
        } catch {
            do {
                try writeFiles(previous)
                let built = userDir.appendingPathComponent("build/default.yaml")
                if FileManager.default.fileExists(atPath: built.path) { try FileManager.default.removeItem(at: built) }
                try deployLive()
                var entries = loadLog()
                if let failed = entries.popLast() {
                    try? saveLog(entries)
                    if let id = failed.id { try? FileManager.default.removeItem(at: backupStoreDir.appendingPathComponent(id, isDirectory: true)) }
                }
            } catch let recErr { throw RimeKitError.recoveryFailed("配置恢复失败：\(recErr.localizedDescription)") }
            throw error
        }
        if isLiveHomeRime {
            lines.append("已重新部署")
            var entries = loadLog()
            if !entries.isEmpty { entries[entries.count - 1].lines = lines; try saveLog(entries) }
        }
        return lines
    }

    private func savePresetBaseline(name: String, data: Data) throws {
        let dir = backupStoreDir.appendingPathComponent("preset-baseline", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Self.atomicWrite(data: data, to: dir.appendingPathComponent(name))
    }

    private func presetBefore(actionSubstring: String, name: String) throws -> Data {
        let baseline = backupStoreDir.appendingPathComponent("preset-baseline/\(name)")
        if Self.isFile(baseline) { return try Data(contentsOf: baseline) }
        for entry in loadLog().reversed() where entry.action.contains(actionSubstring) {
            if let id = entry.id {
                let p = backupStoreDir.appendingPathComponent("\(id)/\(name)")
                if Self.isFile(p) { return try Data(contentsOf: p) }
            }
        }
        throw RimeKitError.invalidInput("没有启用前的备份，不能停用")
    }
}
