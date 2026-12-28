import Foundation
import Observation
import RimeKitCore

enum StatusTone: Equatable { case neutral, ok, err }
enum ActiveOperation: Equatable { case none, savingAppearance, restoring, togglingIce, togglingModel, installingIce, installingModel }
enum AppearanceSlot: String, CaseIterable, Equatable { case light, dark }

struct AppearanceDraft: Equatable {
    var schemeId: String
    var darkSchemeId: String
    var isHorizontal: Bool
    var pageSize, fontPoint, labelFontPoint: Int
    var inlinePreedit: Bool
    var font: String
}

final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    func reset() { lock.lock(); cancelled = false; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}

@MainActor
@Observable
final class AppViewModel {
    var selectedSchemeId = "macos_dark"
    var selectedDarkSchemeId = "macos_dark"
    var activeAppearanceSlot: AppearanceSlot = .light
    private var isDarkSchemeLinked = true
    var isHorizontal = false
    var pageSize = 8
    var fontPoint = 16
    var labelFontPoint = 12
    var inlinePreedit = true
    var selectedFont = "PingFang SC"
    var trialText = ""
    var fontOptions: [FontOption] = FontCatalog.curated
    private var installedCJKFonts: [FontOption] = []

    private var store: RimeStore?
    private(set) var squirrelYaml = ""
    private(set) var defaultYaml = ""
    private var savedDraft: AppearanceDraft?

    var isSquirrelInstalled = true
    var isExampleMode = false
    var missingConfigFiles: [String] = []
    var hasLoadedStatus = false
    var iceInstalled = false
    var iceEnabled = false
    var modelInstalled = false
    var wanxiangEnabled = false

    var activeOperation: ActiveOperation = .none
    var installProgressFraction = 0.0
    var installProgressPercent: Int? = nil
    var installPhaseText = ""
    var toastMessage: String? = nil
    var toastTone: StatusTone = .neutral
    private var toastDismissTask: Task<Void, Never>?
    var logEntries: [LogEntry] = []
    private let installCancelFlag = CancellationFlag()

    var currentDraft: AppearanceDraft {
        AppearanceDraft(schemeId: selectedSchemeId, darkSchemeId: selectedDarkSchemeId, isHorizontal: isHorizontal, pageSize: clamp(pageSize, 1, 9), fontPoint: clamp(fontPoint, 10, 28), labelFontPoint: clamp(labelFontPoint, 8, 24), inlinePreedit: inlinePreedit, font: selectedFont)
    }
    var activeSchemeId: String { activeAppearanceSlot == .light ? selectedSchemeId : selectedDarkSchemeId }
    var currentSchemeName: String { SchemeCatalog.scheme(id: activeSchemeId)?.name ?? activeSchemeId }
    var lightSchemeShortName: String { Self.shortSchemeName(for: selectedSchemeId) }
    var darkSchemeShortName: String { Self.shortSchemeName(for: selectedDarkSchemeId) }

    static func shortSchemeName(for id: String) -> String {
        guard let name = SchemeCatalog.scheme(id: id)?.name else { return id }
        if let i = name.firstIndex(of: "／") { return String(name[..<i]).trimmingCharacters(in: .whitespaces) }
        if let r = name.range(of: " / ") { return String(name[..<r.lowerBound]).trimmingCharacters(in: .whitespaces) }
        return name
    }

    func selectScheme(_ id: String) {
        switch activeAppearanceSlot {
        case .light:
            selectedSchemeId = id
            if isDarkSchemeLinked {
                selectedDarkSchemeId = SchemeCatalog.darkSchemeId(for: id)
            }
        case .dark:
            selectedDarkSchemeId = id
            isDarkSchemeLinked = (id == SchemeCatalog.darkSchemeId(for: selectedSchemeId))
        }
    }
    var currentFontShortName: String {
        fontOptions.first(where: { $0.familyName == selectedFont })?.displayName
            .replacingOccurrences(of: " Slab GB", with: "").replacingOccurrences(of: "（当前配置）", with: "") ?? selectedFont
    }
    var isDirty: Bool { savedDraft.map { currentDraft != $0 } ?? false }
    var isBusy: Bool { activeOperation != .none }
    var isInstalling: Bool { activeOperation == .installingIce || activeOperation == .installingModel }
    var canSaveAppearance: Bool { isDirty && !isBusy && !isExampleMode }
    var canRestore: Bool { !isBusy && !isExampleMode && logEntries.contains(where: { $0.id != nil }) }
    var hasLogContent: Bool { !formattedLogText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var formattedLogText: String {
        logEntries.map { $0.lines.joined(separator: "\n") }.joined(separator: "\n\n")
            .replacingOccurrences(of: "没有改文件", with: "已经是这样，没有写入")
            .replacingOccurrences(of: "保存并重新部署", with: "保存外观")
            .replacingOccurrences(of: "还原上一次", with: "撤回上次写入")
            .replacingOccurrences(of: "已经是这份备份", with: "已经是上次写入的内容")
    }

    var icePillLabel: String { pillLabel(name: "雾凇", installing: activeOperation == .installingIce, installed: iceInstalled, enabled: iceEnabled) }
    var modelPillLabel: String { pillLabel(name: "万象", installing: activeOperation == .installingModel, installed: modelInstalled, enabled: wanxiangEnabled) }
    var iceStateText: String { stateText(installing: activeOperation == .installingIce, installed: iceInstalled, enabled: iceEnabled) }
    var modelStateText: String { stateText(installing: activeOperation == .installingModel, installed: modelInstalled, enabled: wanxiangEnabled) }
    var iceButtonTitle: String { activeOperation == .installingIce ? "取消安装" : (!iceInstalled ? "安装" : (iceEnabled ? "停用" : "启用")) }
    var modelButtonTitle: String { activeOperation == .installingModel ? "取消安装" : (!modelInstalled ? "安装" : (wanxiangEnabled ? "停用" : "启用")) }
    var canClickIceButton: Bool { activeOperation == .installingIce || (hasLoadedStatus && !isBusy && !isExampleMode) }
    var canClickModelButton: Bool { activeOperation == .installingModel || (hasLoadedStatus && !isBusy && !isExampleMode) }

    private func pillLabel(name: String, installing: Bool, installed: Bool, enabled: Bool) -> String {
        if installing { return "\(name)安装中" }
        if isExampleMode || !hasLoadedStatus { return name }
        return !installed ? "\(name)未装" : (enabled ? "\(name)已启" : "\(name)未启")
    }
    private func stateText(installing: Bool, installed: Bool, enabled: Bool) -> String {
        if installing { return installPhaseText.isEmpty ? "正在安装" : installPhaseText }
        if isExampleMode { return "示例模式" }
        return !installed ? "未安装" : (enabled ? "已启用" : "未启用")
    }

    init() {
        Task {
            let detected = await Task.detached(priority: .utility) { FontCatalog.detectInstalledCJKFonts() }.value
            installedCJKFonts = detected
            fontOptions = FontCatalog.allOptions(installedCJK: detected, currentFont: selectedFont)
        }
        Task { await reloadFromDisk(showFeedback: false) }
    }

    private static func locateFixturesDir() -> URL? {
        let fm = FileManager.default
        for url in [Bundle.main.resourceURL?.appendingPathComponent("fixtures"), URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("fixtures")].compactMap({ $0 }) {
            if fm.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    func showToast(_ message: String, tone: StatusTone, autoDismiss: Bool) {
        toastDismissTask?.cancel(); toastMessage = message; toastTone = tone
        guard autoDismiss else { return }
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            if self?.toastMessage == message { self?.toastMessage = nil }
        }
    }
    func dismissToast() { toastDismissTask?.cancel(); toastMessage = nil }

    func reloadFromDisk(showFeedback: Bool = false) async {
        guard !isBusy else { return }
        let fixtures = Self.locateFixturesDir()
        let res: Result<(RimeStore, ConfigFiles, PresetStatus, [LogEntry]), Error> = await Task.detached(priority: .userInitiated) {
            do { let s = try RimeStore(exampleFixturesDir: fixtures); return .success((s, s.readConfigFiles(), s.presetStatus(), s.loadLog())) }
            catch { return .failure(error) }
        }.value
        switch res {
        case let .success((s, files, status, entries)):
            store = s; applySnapshot(files: files, status: status, entries: entries); applyLoadedConfigToDraft()
            if showFeedback {
                if status.isExampleMode { showToast("仍未检测到 ~/Library/Rime，当前为示例预览", tone: .err, autoDismiss: false) }
                else if !status.missingConfigFiles.isEmpty { showToast("缺少配置文件，请先在鼠须管中重新部署", tone: .err, autoDismiss: false) }
                else { showToast("已重新读取当前配置", tone: .ok, autoDismiss: true) }
            }
        case let .failure(err):
            hasLoadedStatus = true; showToast(err.localizedDescription, tone: .err, autoDismiss: false)
        }
    }

    private func applySnapshot(files: ConfigFiles, status: PresetStatus, entries: [LogEntry]) {
        squirrelYaml = files.squirrelYaml ?? ""; defaultYaml = files.defaultYaml ?? ""
        isSquirrelInstalled = status.isSquirrelInstalled; isExampleMode = status.isExampleMode; missingConfigFiles = status.missingConfigFiles
        iceInstalled = status.iceFiles; iceEnabled = status.ice; modelInstalled = status.modelFile; wanxiangEnabled = status.wanxiang
        logEntries = entries; hasLoadedStatus = true
    }

    private func applyLoadedConfigToDraft() {
        let initStyle = PanelPatcher.previewInput(yaml: squirrelYaml, schemeId: "macos_light").style
        if let saved = initStyle["color_scheme"]?.stringValue, SchemeCatalog.scheme(id: saved) != nil { selectedSchemeId = saved } else { selectedSchemeId = "macos_dark" }
        if let savedDark = initStyle["color_scheme_dark"]?.stringValue, SchemeCatalog.scheme(id: savedDark) != nil {
            selectedDarkSchemeId = savedDark
        } else {
            selectedDarkSchemeId = SchemeCatalog.darkSchemeId(for: selectedSchemeId)
        }
        isDarkSchemeLinked = (selectedDarkSchemeId == SchemeCatalog.darkSchemeId(for: selectedSchemeId))
        pageSize = clamp(PanelPatcher.parsePageSize(from: defaultYaml) ?? 8, 1, 9)
        let active = PanelPatcher.previewInput(yaml: squirrelYaml, schemeId: selectedSchemeId)
        func pick(_ k: String) -> ScalarValue? { active.scheme[k] ?? active.style[k] }
        let font = pick("font_face")?.stringValue ?? initStyle["font_face"]?.stringValue ?? "PingFang SC"
        selectedFont = font.isEmpty ? "PingFang SC" : font
        fontOptions = FontCatalog.allOptions(installedCJK: installedCJKFonts, currentFont: selectedFont)
        let fp = pick("font_point")?.intValue ?? 16
        fontPoint = clamp(fp, 10, 28)
        labelFontPoint = clamp(pick("label_font_point")?.intValue ?? fp, 8, 24)
        inlinePreedit = pick("inline_preedit")?.boolValue ?? true
        isHorizontal = PanelPatcher.resolvePanel(style: active.style, scheme: active.scheme).layout == .linear
        savedDraft = currentDraft
    }

    private func refreshStatusAndFiles() async {
        guard let store else { return }
        let snap = await Task.detached(priority: .userInitiated) { (store.readConfigFiles(), store.presetStatus(), store.loadLog()) }.value
        applySnapshot(files: snap.0, status: snap.1, entries: snap.2)
    }

    func previewState(for overrideSchemeId: String? = nil) -> CandidatePreviewState {
        let targetId = overrideSchemeId ?? selectedSchemeId
        let base = SchemeCatalog.scheme(id: targetId) ?? SchemeCatalog.all[0]
        let input = PanelPatcher.previewInput(yaml: squirrelYaml, schemeId: base.id)
        let layoutStr = isHorizontal ? "linear" : "stacked"
        let fp = clamp(fontPoint, 10, 28), lfp = clamp(labelFontPoint, 8, 24), ps = clamp(pageSize, 1, 9)
        var style = input.style
        style["font_face"] = .string(selectedFont); style["candidate_list_layout"] = .string(layoutStr)
        style["font_point"] = .number(Double(fp)); style["label_font_point"] = .number(Double(lfp)); style["inline_preedit"] = .bool(inlinePreedit)

        var merged: [String: ScalarValue] = [:]
        for (k, v) in base.toDictionary() { merged[k] = PanelPatcher.parseScalar(v) }
        for (k, v) in input.scheme { merged[k] = v }
        var resolvedScheme = merged
        for (k, v) in [("font_face", ScalarValue.string(selectedFont)), ("label_font_face", .string(selectedFont)), ("candidate_list_layout", .string(layoutStr)), ("horizontal", .bool(isHorizontal)), ("font_point", .number(Double(fp))), ("label_font_point", .number(Double(lfp))), ("inline_preedit", .bool(inlinePreedit))] where resolvedScheme[k] != nil {
            resolvedScheme[k] = v
        }
        let resolved = PanelPatcher.resolvePanel(style: style, scheme: resolvedScheme)
        func hex(_ k: String) -> String? { merged[k]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } }
        return CandidatePreviewState(
            schemeId: base.id, labelStyle: base.labelStyle, resolved: resolved, pageSize: ps, fontFace: resolved.fontFace ?? selectedFont,
            backColorHex: hex("back_color") ?? base.backColor, borderColorHex: hex("border_color") ?? base.borderColor,
            candidateTextColorHex: hex("candidate_text_color") ?? base.candidateTextColor, labelColorHex: hex("label_color") ?? base.labelColor,
            commentTextColorHex: hex("comment_text_color") ?? base.commentTextColor,
            hilitedBackColorHex: hex("hilited_candidate_back_color") ?? hex("hilited_back_color") ?? base.hilitedCandidateBackColor ?? base.hilitedBackColor,
            hilitedTextColorHex: hex("hilited_candidate_text_color") ?? base.hilitedCandidateTextColor,
            hilitedLabelColorHex: hex("hilited_candidate_label_color") ?? hex("hilited_label_color") ?? base.hilitedCandidateLabelColor ?? base.hilitedLabelColor,
            hilitedCommentColorHex: hex("hilited_comment_text_color") ?? base.hilitedCommentTextColor
        )
    }

    func saveAppearance() async {
        guard canSaveAppearance, let store else { return }
        let draft = currentDraft, def = SchemeCatalog.scheme(id: draft.schemeId), darkDef = SchemeCatalog.scheme(id: draft.darkSchemeId)
        activeOperation = .savingAppearance; showToast("正在保存外观…", tone: .neutral, autoDismiss: false)
        let res: Result<[String], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.applyAppearance(scheme: draft.schemeId, darkScheme: draft.darkSchemeId, layout: draft.isHorizontal ? .linear : .stacked, font: draft.font, pageSize: draft.pageSize, style: StyleOverrides(inlinePreedit: draft.inlinePreedit, fontPoint: draft.fontPoint, labelFontPoint: draft.labelFontPoint), definition: def, darkDefinition: darkDef)) }
            catch { return .failure(error) }
        }.value
        activeOperation = .none
        switch res {
        case let .success(lines):
            let unchanged = lines.contains { $0.contains("已经是这样，没有写入") || $0.contains("没有改文件") }
            savedDraft = draft
            showToast(unchanged ? "已经是这样，没有写入" : (lines.contains("已重新部署") ? "已保存外观并重新部署" : "已保存外观"), tone: .ok, autoDismiss: true)
        case let .failure(err):
            showToast(err.localizedDescription, tone: .err, autoDismiss: false)
        }
        await refreshStatusAndFiles()
    }

    func restoreLatest() async {
        guard canRestore, let store else { return }
        activeOperation = .restoring; showToast("正在撤回上次写入…", tone: .neutral, autoDismiss: false)
        let res: Result<[String], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.restoreLatest()) } catch { return .failure(error) }
        }.value
        activeOperation = .none
        switch res {
        case let .success(lines):
            let unchanged = lines.contains { $0.contains("已经是上次写入的内容") || $0.contains("已经是这份备份") }
            await refreshStatusAndFiles()
            if !unchanged { applyLoadedConfigToDraft() }
            showToast(unchanged ? "已经是上次写入的内容" : "已撤回上次写入", tone: .ok, autoDismiss: true)
        case let .failure(err):
            showToast(err.localizedDescription, tone: .err, autoDismiss: false); await refreshStatusAndFiles()
        }
    }

    func handleIceAction() async {
        if activeOperation == .installingIce { cancelInstall(); return }
        guard canClickIceButton else { return }
        if !iceInstalled { await startInstall(isIce: true) } else { await togglePreset(isIce: true, enable: !iceEnabled) }
    }

    func handleModelAction() async {
        if activeOperation == .installingModel { cancelInstall(); return }
        guard canClickModelButton else { return }
        if !modelInstalled { await startInstall(isIce: false) } else { await togglePreset(isIce: false, enable: !wanxiangEnabled) }
    }

    private func togglePreset(isIce: Bool, enable: Bool) async {
        guard let store else { return }
        let name = isIce ? "雾凇拼音" : "万象语法模型", verb = enable ? "启用" : "停用"
        activeOperation = isIce ? .togglingIce : .togglingModel
        showToast("正在\(verb)\(name)…", tone: .neutral, autoDismiss: false)
        let res: Result<[String], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.applyPreset(ice: isIce ? enable : nil, wanxiang: isIce ? nil : enable)) } catch { return .failure(error) }
        }.value
        activeOperation = .none
        switch res {
        case let .success(lines):
            let unchanged = lines.contains { $0.contains("已经是这样，没有写入") || $0.contains("没有改文件") }
            showToast(unchanged ? "已经是这样，没有写入" : "已\(verb)\(name)", tone: .ok, autoDismiss: true)
        case let .failure(err):
            showToast(err.localizedDescription, tone: .err, autoDismiss: false)
        }
        await refreshStatusAndFiles()
    }

    private func startInstall(isIce: Bool) async {
        guard let store else { return }
        let name = isIce ? "雾凇拼音" : "万象语法模型"
        installCancelFlag.reset(); installProgressFraction = 0; installProgressPercent = nil; installPhaseText = "正在准备…"
        activeOperation = isIce ? .installingIce : .installingModel
        showToast("正在准备安装\(name)…", tone: .neutral, autoDismiss: false)
        let flag = installCancelFlag
        let onProgress: @Sendable (DownloadProgress) -> Void = { [weak self] p in
            let pct: Int? = p.totalBytes > 0 ? min(100, max(0, Int(floor(p.fraction * 100)))) : nil
            let frac = p.totalBytes > 0 ? min(1, max(0, p.fraction)) : 0
            let msg = p.phase + (pct.map { " \($0)%" } ?? "")
            Task { @MainActor [weak self] in
                guard let self, self.isInstalling else { return }
                self.installProgressFraction = frac; self.installProgressPercent = pct; self.installPhaseText = p.phase
                self.showToast(msg, tone: .neutral, autoDismiss: false)
            }
        }
        let res: Result<[String], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(isIce ? try await store.installIce(progress: onProgress, isCancelled: { flag.isCancelled }) : try await store.installModel(progress: onProgress, isCancelled: { flag.isCancelled })) }
            catch { return .failure(error) }
        }.value
        activeOperation = .none; installProgressFraction = 0; installProgressPercent = nil; installPhaseText = ""
        switch res {
        case .success: showToast("已安装\(name)", tone: .ok, autoDismiss: true)
        case let .failure(err):
            if let r = err as? RimeKitError, r == .cancelled { showToast("已取消安装", tone: .neutral, autoDismiss: true) }
            else { showToast(err.localizedDescription, tone: .err, autoDismiss: false) }
        }
        await refreshStatusAndFiles()
    }

    func cancelInstall() { installCancelFlag.cancel(); showToast("正在取消…", tone: .neutral, autoDismiss: false) }
    func clampNumericFields() { pageSize = clamp(pageSize, 1, 9); fontPoint = clamp(fontPoint, 10, 28); labelFontPoint = clamp(labelFontPoint, 8, 24) }
    private func clamp(_ v: Int, _ lo: Int, _ hi: Int) -> Int { Swift.min(hi, Swift.max(lo, v)) }
}

struct CandidatePreviewState: Equatable {
    let schemeId: String
    let labelStyle: String?
    let resolved: ResolvedPanel
    let pageSize: Int
    let fontFace: String
    let backColorHex, borderColorHex, candidateTextColorHex, labelColorHex, commentTextColorHex: String?
    let hilitedBackColorHex, hilitedTextColorHex, hilitedLabelColorHex, hilitedCommentColorHex: String?
}
