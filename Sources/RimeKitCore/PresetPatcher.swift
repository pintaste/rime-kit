import Foundation

public enum RimeIceInfo {
    public static let id = "rime_ice"
    public static let name = "雾凇拼音"
    public static let repo = "iDvel/rime-ice"
    public static let url = "https://github.com/iDvel/rime-ice"
    public static let zipURL = "https://github.com/iDvel/rime-ice/archive/refs/heads/main.zip"
    public static let schemaMark = "rime_ice.schema.yaml"
}

public enum WanxiangModelInfo {
    public static let id = "wanxiang-lts-zh-hans"
    public static let name = "万象语法模型"
    public static let file = "wanxiang-lts-zh-hans.gram"
    public static let url = "https://github.com/amzxyz/RIME-LMDG/releases/download/LTS/wanxiang-lts-zh-hans.gram"
    public static let expectedBytes: Int64 = 418_078_764
    public static let grammarParams: [(key: String, value: String)] = [
        ("language", "wanxiang-lts-zh-hans"), ("collocation_max_length", "6"),
        ("collocation_min_length", "3"), ("collocation_penalty", "-14"),
        ("non_collocation_penalty", "-6"), ("weak_collocation_penalty", "-100"), ("rear_penalty", "-20"),
    ]
    public static let translatorParams: [(key: String, value: String)] = [
        ("contextual_suggestions", "false"), ("max_homophones", "8"),
    ]
}

public struct PresetStatus: Equatable, Codable, Sendable {
    public let ice, wanxiang, iceFiles, modelFile, isExampleMode, isSquirrelInstalled: Bool
    public let missingConfigFiles: [String]
    public init(ice: Bool, wanxiang: Bool, iceFiles: Bool, modelFile: Bool, isExampleMode: Bool, isSquirrelInstalled: Bool, missingConfigFiles: [String]) {
        self.ice = ice; self.wanxiang = wanxiang; self.iceFiles = iceFiles; self.modelFile = modelFile
        self.isExampleMode = isExampleMode; self.isSquirrelInstalled = isSquirrelInstalled; self.missingConfigFiles = missingConfigFiles
    }
}

public enum PresetPatcher {
    private static let grammarBlockBytes: [UInt8] = Array((["  grammar:"] + WanxiangModelInfo.grammarParams.map { "    \($0.key): \($0.value)" }).joined(separator: "\n").utf8)

    @inline(__always)
    private static func schemaOnLine(_ b: UnsafeBufferPointer<UInt8>, _ line: UTF8Buf.Span) -> UTF8Buf.Span? {
        let t = UTF8Buf.trim(b, line)
        guard !t.isEmpty && b[t.start] == 45 else { return nil }
        let afterDash = UTF8Buf.trim(b, .init(start: t.start + 1, end: t.end))
        guard UTF8Buf.startsWith(b, afterDash, "schema:") else { return nil }
        var val = UTF8Buf.trim(b, .init(start: afterDash.start + 7, end: afterDash.end))
        if let hash = UTF8Buf.firstByte(b, val, 35) { val = UTF8Buf.trim(b, .init(start: val.start, end: hash)) }
        return val.isEmpty ? nil : val
    }

    public static func enableSchema(yaml: String, schemaId: String) throws -> String {
        try UTF8Buf.withBytes(schemaId) { idB in
            guard UTF8Buf.isASCIIIdent(idB, .init(start: 0, end: idB.count)) else { throw RimeKitError.invalidInput("方案 id 无效") }
            return try UTF8Buf.withBytes(yaml) { b in
                var spans: [UTF8Buf.Span] = []; spans.reserveCapacity(24)
                var alreadyPresent = false
                UTF8Buf.forEachLine(b) { sp in
                    spans.append(sp)
                    if !alreadyPresent, let s = schemaOnLine(b, sp), UTF8Buf.equalsBytes(b, s, idB) { alreadyPresent = true }
                }
                if alreadyPresent { return yaml }

                var out: [UInt8] = []; out.reserveCapacity(b.count + idB.count + 32)
                if let listIdx = spans.firstIndex(where: { UTF8Buf.indent(b, $0) == 2 && UTF8Buf.equals(b, UTF8Buf.trim(b, $0), "schema_list:") }) {
                    var endIdx = listIdx + 1
                    while endIdx < spans.count && !UTF8Buf.isTopPatchChild(b, spans[endIdx]) { endIdx += 1 }
                    while endIdx > listIdx + 1 && UTF8Buf.trim(b, spans[endIdx - 1]).isEmpty { endIdx -= 1 }
                    for i in 0..<spans.count {
                        if i == endIdx { UTF8Buf.appendLit(&out, "\n    - schema: "); out.append(contentsOf: idB) }
                        if i > 0 { out.append(10) }
                        UTF8Buf.append(&out, b, spans[i])
                    }
                    if endIdx == spans.count { UTF8Buf.appendLit(&out, "\n    - schema: "); out.append(contentsOf: idB) }
                    return String(decoding: out, as: UTF8.self)
                }
                guard let patchIdx = spans.firstIndex(where: { UTF8Buf.indent(b, $0) == 0 && UTF8Buf.equals(b, UTF8Buf.trim(b, $0), "patch:") }) else {
                    throw RimeKitError.patchFailed("找不到 patch")
                }
                for i in 0..<spans.count {
                    if i > 0 { out.append(10) }
                    UTF8Buf.append(&out, b, spans[i])
                    if i == patchIdx { UTF8Buf.appendLit(&out, "\n  schema_list:\n    - schema: "); out.append(contentsOf: idB) }
                }
                return String(decoding: out, as: UTF8.self)
            }
        }
    }

    public static func disableSchema(yaml: String, schemaId: String) throws -> String {
        try UTF8Buf.withBytes(schemaId) { idB in
            guard UTF8Buf.isASCIIIdent(idB, .init(start: 0, end: idB.count)) else { throw RimeKitError.invalidInput("方案 id 无效") }
            return try UTF8Buf.withBytes(yaml) { b in
                var out: [UInt8] = []; out.reserveCapacity(b.count)
                var removed = false, hasOther = false, firstLine = true
                UTF8Buf.forEachLine(b) { sp in
                    if let s = schemaOnLine(b, sp) {
                        if UTF8Buf.equalsBytes(b, s, idB) { removed = true; return }
                        hasOther = true
                    }
                    if !firstLine { out.append(10) }; firstLine = false
                    UTF8Buf.append(&out, b, sp)
                }
                if !removed { return yaml }
                guard hasOther else { throw RimeKitError.patchFailed("方案列表里只有雾凇，停用后没有输入方案") }
                return String(decoding: out, as: UTF8.self)
            }
        }
    }

    public static func applyGrammar(yaml: String) throws -> String {
        try UTF8Buf.withBytes(yaml) { b in
            var spans: [UTF8Buf.Span] = []; spans.reserveCapacity(32)
            UTF8Buf.forEachLine(b) { spans.append($0) }

            let hdrIdx = spans.firstIndex(where: { UTF8Buf.indent(b, $0) == 2 && UTF8Buf.equals(b, UTF8Buf.trim(b, $0), "grammar:") })
            let patchIdx = hdrIdx == nil ? spans.firstIndex(where: { UTF8Buf.indent(b, $0) == 0 && UTF8Buf.equals(b, UTF8Buf.trim(b, $0), "patch:") }) : nil
            guard hdrIdx != nil || patchIdx != nil else { throw RimeKitError.patchFailed("找不到 patch") }

            var skipEnd = -1
            if let h = hdrIdx {
                skipEnd = h + 1
                while skipEnd < spans.count && !UTF8Buf.isTopPatchChild(b, spans[skipEnd]) { skipEnd += 1 }
            }

            var seenT0 = false, seenT1 = false
            var out: [UInt8] = []; out.reserveCapacity(b.count + grammarBlockBytes.count + 96)
            var firstLine = true, i = 0
            while i < spans.count {
                if let h = hdrIdx, i == h {
                    if !firstLine { out.append(10) }; firstLine = false
                    out.append(contentsOf: grammarBlockBytes)
                    i = skipEnd; continue
                }
                let sp = spans[i]
                if !firstLine { out.append(10) }; firstLine = false
                if !seenT0 && UTF8Buf.startsWith(b, sp, "  translator/contextual_suggestions:") {
                    seenT0 = true; UTF8Buf.appendLit(&out, "  translator/contextual_suggestions: false")
                } else if !seenT1 && UTF8Buf.startsWith(b, sp, "  translator/max_homophones:") {
                    seenT1 = true; UTF8Buf.appendLit(&out, "  translator/max_homophones: 8")
                } else {
                    UTF8Buf.append(&out, b, sp)
                }
                if let p = patchIdx, i == p {
                    out.append(10); out.append(contentsOf: grammarBlockBytes)
                }
                i += 1
            }

            if !seenT0 || !seenT1 {
                if out.last != 10 { out.append(10) }
                if !seenT0 { UTF8Buf.appendLit(&out, "  translator/contextual_suggestions: false\n") }
                if !seenT1 { UTF8Buf.appendLit(&out, "  translator/max_homophones: 8\n") }
            }
            return String(decoding: out, as: UTF8.self)
        }
    }

    public static func applyPresets(files: [String: String], ice: Bool? = nil, wanxiang: Bool = false) throws -> [String: String] {
        var next = files
        if let ice {
            guard let menu = next["default.custom.yaml"] else { throw RimeKitError.missingConfig("缺少 default.custom.yaml") }
            next["default.custom.yaml"] = ice ? try enableSchema(yaml: menu, schemaId: RimeIceInfo.id) : try disableSchema(yaml: menu, schemaId: RimeIceInfo.id)
        }
        if wanxiang {
            guard let iceYaml = next["rime_ice.custom.yaml"] else { throw RimeKitError.missingConfig("缺少 rime_ice.custom.yaml") }
            next["rime_ice.custom.yaml"] = try applyGrammar(yaml: iceYaml)
        }
        return next
    }

    public static func presetStatus(files: [String: String]) -> (ice: Bool, wanxiang: Bool) {
        var iceOn = false, wanxiangOn = false
        if let menu = files["default.custom.yaml"] {
            UTF8Buf.withBytes(menu) { b in
                UTF8Buf.forEachLine(b) { sp in
                    if !iceOn, let s = schemaOnLine(b, sp), UTF8Buf.equals(b, s, "rime_ice") { iceOn = true }
                }
            }
        }
        if let iceYaml = files["rime_ice.custom.yaml"] {
            UTF8Buf.withBytes(iceYaml) { b in
                UTF8Buf.forEachLine(b) { sp in
                    guard !wanxiangOn else { return }
                    let t = UTF8Buf.trim(b, sp)
                    guard UTF8Buf.startsWith(b, t, "language:") else { return }
                    var v = UTF8Buf.trim(b, .init(start: t.start + 9, end: t.end))
                    if let hash = UTF8Buf.firstByte(b, v, 35) { v = UTF8Buf.trim(b, .init(start: v.start, end: hash)) }
                    if v.count >= 2 && b[v.start] == 34 && b[v.end - 1] == 34 { v = .init(start: v.start + 1, end: v.end - 1) }
                    if UTF8Buf.equals(b, v, "wanxiang-lts-zh-hans") { wanxiangOn = true }
                }
            }
        }
        return (ice: iceOn, wanxiang: wanxiangOn)
    }
}
