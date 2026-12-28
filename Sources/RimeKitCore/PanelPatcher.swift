import Foundation

public enum CandidateLayout: String, CaseIterable, Codable, Equatable, Hashable, Sendable { case stacked, linear }

public enum ScalarValue: Equatable, Hashable, Sendable {
    case string(String), number(Double), bool(Bool)
    public var stringValue: String? { if case .string(let v) = self { return v }; return nil }
    public var doubleValue: Double? { if case .number(let v) = self { return v }; return nil }
    public var intValue: Int? { if case .number(let v) = self { return Int(v) }; return nil }
    public var boolValue: Bool? { if case .bool(let v) = self { return v }; return nil }
    public var asString: String {
        switch self {
        case .string(let v): v
        case .number(let v): v.rounded(.towardZero) == v ? String(Int(v)) : String(v)
        case .bool(let v): v ? "true" : "false"
        }
    }
}

public struct EdgeInset: Equatable, Hashable, Sendable {
    public let width, height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
}

public struct ResolvedPanel: Equatable, Sendable {
    public let fontFace: String?
    public let cornerRadius, hilitedCornerRadius, fontPoint, labelFontPoint: Double
    public let edgeInset: EdgeInset
    public let showPreedit: Bool
    public let highlightShadow, panelShadow: Double
    public let layout: CandidateLayout
    public let lineSpacing, candidateSpacing: Double
    public init(fontFace: String?, cornerRadius: Double, hilitedCornerRadius: Double, fontPoint: Double, labelFontPoint: Double, edgeInset: EdgeInset, showPreedit: Bool, highlightShadow: Double, panelShadow: Double, layout: CandidateLayout, lineSpacing: Double, candidateSpacing: Double = 0) {
        self.fontFace = fontFace; self.cornerRadius = cornerRadius; self.hilitedCornerRadius = hilitedCornerRadius
        self.fontPoint = fontPoint; self.labelFontPoint = labelFontPoint; self.edgeInset = edgeInset
        self.showPreedit = showPreedit; self.highlightShadow = highlightShadow; self.panelShadow = panelShadow
        self.layout = layout; self.lineSpacing = lineSpacing; self.candidateSpacing = candidateSpacing
    }
}

public struct PreviewInputResult: Equatable, Sendable {
    public let style, scheme: [String: ScalarValue]
    public init(style: [String: ScalarValue], scheme: [String: ScalarValue]) { self.style = style; self.scheme = scheme }
}

public struct StyleOverrides: Equatable, Sendable {
    public var inlinePreedit: Bool?
    public var fontPoint, labelFontPoint: Int?
    public init(inlinePreedit: Bool? = nil, fontPoint: Int? = nil, labelFontPoint: Int? = nil) {
        self.inlinePreedit = inlinePreedit; self.fontPoint = fontPoint; self.labelFontPoint = labelFontPoint
    }
}

public struct PatchSelection: Equatable, Sendable {
    public let scheme: String
    public let darkScheme: String?
    public let layout: CandidateLayout
    public let font: String
    public let style: StyleOverrides
    public let definition: ColorSchemeDefinition?
    public let darkDefinition: ColorSchemeDefinition?
    public let rawDefinition: [String: String]?
    public init(scheme: String, darkScheme: String? = nil, layout: CandidateLayout, font: String, style: StyleOverrides = StyleOverrides(), definition: ColorSchemeDefinition? = nil, darkDefinition: ColorSchemeDefinition? = nil, rawDefinition: [String: String]? = nil) {
        self.scheme = scheme; self.darkScheme = darkScheme; self.layout = layout; self.font = font; self.style = style
        self.definition = definition; self.darkDefinition = darkDefinition; self.rawDefinition = rawDefinition
    }
}

/// Zero-malloc UTF-8 buffer scanner operating directly on `UnsafeBufferPointer<UInt8>`.
enum UTF8Buf {
    struct Span { let start, end: Int; @inline(__always) var count: Int { end - start }; @inline(__always) var isEmpty: Bool { end <= start } }

    @inline(__always)
    static func withBytes<R>(_ s: String, _ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R {
        var copy = s
        return try copy.withUTF8(body)
    }

    @inline(__always)
    static func forEachLine(_ b: UnsafeBufferPointer<UInt8>, _ body: (Span) -> Void) {
        let n = b.count
        var start = 0, i = 0
        while i < n {
            if b[i] == 10 {
                let end = (i > start && b[i - 1] == 13) ? i - 1 : i
                body(Span(start: start, end: end))
                start = i + 1
            }
            i += 1
        }
        let end = (n > start && b[n - 1] == 13) ? n - 1 : n
        body(Span(start: start, end: end))
    }

    @inline(__always) static func trim(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span) -> Span {
        var s = sp.start, e = sp.end
        while s < e && (b[s] == 32 || b[s] == 9 || b[s] == 13) { s += 1 }
        while e > s && (b[e - 1] == 32 || b[e - 1] == 9 || b[e - 1] == 13) { e -= 1 }
        return Span(start: s, end: e)
    }

    @inline(__always) static func indent(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span) -> Int {
        var i = sp.start; while i < sp.end && b[i] == 32 { i += 1 }; return i - sp.start
    }

    @inline(__always) static func startsWith(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span, _ lit: StaticString) -> Bool {
        let m = lit.utf8CodeUnitCount
        guard sp.count >= m else { return false }
        let base = sp.start
        return lit.withUTF8Buffer { l in
            for i in 0..<m where b[base + i] != l[i] { return false }
            return true
        }
    }

    @inline(__always) static func equals(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span, _ lit: StaticString) -> Bool {
        sp.count == lit.utf8CodeUnitCount && startsWith(b, sp, lit)
    }

    @inline(__always) static func equalsBytes(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span, _ other: UnsafeBufferPointer<UInt8>) -> Bool {
        guard sp.count == other.count else { return false }
        let base = sp.start
        for i in 0..<other.count where b[base + i] != other[i] { return false }
        return true
    }

    @inline(__always) static func isASCIIIdent(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span) -> Bool {
        guard !sp.isEmpty else { return false }
        for i in sp.start..<sp.end {
            let c = b[i]
            if !((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 95) { return false }
        }
        return true
    }

    @inline(__always) static func isTopPatchChild(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span) -> Bool {
        guard sp.count >= 3 && b[sp.start] == 32 && b[sp.start + 1] == 32 else { return false }
        let c = b[sp.start + 2]
        return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 34 || c == 35
    }

    @inline(__always) static func firstByte(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span, _ target: UInt8) -> Int? {
        var i = sp.start; while i < sp.end { if b[i] == target { return i }; i += 1 }; return nil
    }

    @inline(__always) static func append(_ out: inout [UInt8], _ b: UnsafeBufferPointer<UInt8>, _ sp: Span) {
        guard sp.count > 0 else { return }
        out.append(contentsOf: UnsafeBufferPointer(start: b.baseAddress!.advanced(by: sp.start), count: sp.count))
    }

    @inline(__always) static func appendLit(_ out: inout [UInt8], _ lit: StaticString) {
        lit.withUTF8Buffer { out.append(contentsOf: $0) }
    }

    @inline(__always) static func str(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span) -> String {
        guard sp.count > 0 else { return "" }
        return String(decoding: UnsafeBufferPointer(start: b.baseAddress!.advanced(by: sp.start), count: sp.count), as: UTF8.self)
    }

    static func splitInlineComment(_ b: UnsafeBufferPointer<UInt8>, _ sp: Span) -> (Span, Span) {
        var inQuote = false, escaped = false, prevSpace = false
        var i = sp.start
        while i < sp.end {
            let c = b[i]
            if inQuote {
                if escaped { escaped = false } else if c == 92 { escaped = true } else if c == 34 { inQuote = false }
            } else {
                if c == 34 { inQuote = true }
                else if c == 35 && prevSpace { return (Span(start: sp.start, end: i - 1), Span(start: i - 1, end: sp.end)) }
            }
            prevSpace = (c == 32); i += 1
        }
        return (sp, Span(start: sp.end, end: sp.end))
    }
}

public enum PanelPatcher {
    private static let skipDefinitionKeys: Set<String> = ["id", "now", "labelStyle"]

    @inline(__always) static func isASCIIIdent(_ s: Substring) -> Bool {
        UTF8Buf.withBytes(String(s)) { UTF8Buf.isASCIIIdent($0, .init(start: 0, end: $0.count)) }
    }

    @inline(__always)
    private static func appendYamlScalar(_ out: inout [UInt8], _ value: String) {
        UTF8Buf.withBytes(value) { b in
            var plain = b.count > 0
            for i in 0..<b.count {
                let c = b[i]
                if !((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 95 || c == 46 || c == 47 || c == 43 || c == 45) {
                    plain = false; break
                }
            }
            if plain { out.append(contentsOf: b); return }
            out.append(34)
            for i in 0..<b.count {
                let c = b[i]
                if c == 92 || c == 34 { out.append(92) }
                out.append(c)
            }
            out.append(34)
        }
    }

    public static func yamlScalar(_ value: String) -> String {
        var out: [UInt8] = []; out.reserveCapacity(value.utf8.count + 4)
        appendYamlScalar(&out, value)
        return String(decoding: out, as: UTF8.self)
    }

    private static func parseDouble(_ b: UnsafeBufferPointer<UInt8>, _ sp: UTF8Buf.Span) -> Double? {
        guard !sp.isEmpty else { return nil }
        var i = sp.start; let neg = b[i] == 45; if neg { i += 1 }
        guard i < sp.end, b[i] >= 48 && b[i] <= 57 else { return nil }
        var intPart = 0.0
        while i < sp.end, b[i] >= 48 && b[i] <= 57 { intPart = intPart * 10 + Double(b[i] - 48); i += 1 }
        if i == sp.end { return neg ? -intPart : intPart }
        guard b[i] == 46 else { return nil }; i += 1
        guard i < sp.end, b[i] >= 48 && b[i] <= 57 else { return nil }
        var frac = 0.0, scale = 0.1
        while i < sp.end, b[i] >= 48 && b[i] <= 57 { frac += Double(b[i] - 48) * scale; scale *= 0.1; i += 1 }
        guard i == sp.end else { return nil }
        return neg ? -(intPart + frac) : (intPart + frac)
    }

    private static func parseScalarSpan(_ b: UnsafeBufferPointer<UInt8>, _ raw: UTF8Buf.Span) -> ScalarValue {
        let (valPart, _) = UTF8Buf.splitInlineComment(b, raw)
        let t = UTF8Buf.trim(b, valPart)
        if t.count >= 2 && b[t.start] == 34 && b[t.end - 1] == 34 {
            var out: [UInt8] = []; out.reserveCapacity(t.count - 2)
            var i = t.start + 1, esc = false
            while i < t.end - 1 {
                let c = b[i]
                if esc { out.append(c); esc = false } else if c == 92 { esc = true } else { out.append(c) }
                i += 1
            }
            if esc { out.append(92) }
            return .string(String(decoding: out, as: UTF8.self))
        }
        if UTF8Buf.equals(b, t, "true") { return .bool(true) }
        if UTF8Buf.equals(b, t, "false") { return .bool(false) }
        if let n = parseDouble(b, t) { return .number(n) }
        return .string(UTF8Buf.str(b, t))
    }

    public static func parseScalar(_ raw: String) -> ScalarValue {
        UTF8Buf.withBytes(raw) { parseScalarSpan($0, .init(start: 0, end: $0.count)) }
    }

    public static func resolvePanel(style: [String: ScalarValue], scheme: [String: ScalarValue]) -> ResolvedPanel {
        @inline(__always) func pick(_ k: String) -> ScalarValue? { scheme[k] ?? style[k] }
        let corner = pick("corner_radius")?.doubleValue ?? 0
        let bw = pick("border_width")?.doubleValue ?? 0, bh = pick("border_height")?.doubleValue ?? 0
        let vertical = pick("text_orientation")?.stringValue == "vertical"
        let fp = pick("font_point")?.doubleValue ?? 16
        let resolvedLayout: CandidateLayout = {
            if let s = scheme["candidate_list_layout"]?.stringValue, let l = CandidateLayout(rawValue: s) { return l }
            if let h = scheme["horizontal"]?.boolValue { return h ? .linear : .stacked }
            if let s = style["candidate_list_layout"]?.stringValue, let l = CandidateLayout(rawValue: s) { return l }
            if let h = style["horizontal"]?.boolValue { return h ? .linear : .stacked }
            return .stacked
        }()
        return ResolvedPanel(
            fontFace: pick("font_face")?.stringValue, cornerRadius: corner,
            hilitedCornerRadius: pick("hilited_corner_radius")?.doubleValue ?? 0,
            fontPoint: fp, labelFontPoint: pick("label_font_point")?.doubleValue ?? fp,
            edgeInset: vertical ? EdgeInset(width: bh + corner, height: bw + corner) : EdgeInset(width: bw + corner, height: bh + corner),
            showPreedit: pick("inline_preedit")?.boolValue != true,
            highlightShadow: pick("shadow_size")?.doubleValue ?? 0, panelShadow: 0,
            layout: resolvedLayout,
            lineSpacing: pick("line_spacing")?.doubleValue ?? 0,
            candidateSpacing: pick("candidate_spacing")?.doubleValue ?? 0
        )
    }

    public static func schemeIDs(in yaml: String) -> Set<String> {
        var ids = Set<String>(), inPresets = false
        UTF8Buf.withBytes(yaml) { b in
            UTF8Buf.forEachLine(b) { line in
                if !inPresets {
                    if UTF8Buf.indent(b, line) == 2 && UTF8Buf.equals(b, UTF8Buf.trim(b, line), "preset_color_schemes:") { inPresets = true }
                    return
                }
                if UTF8Buf.isTopPatchChild(b, line) { inPresets = false; return }
                if UTF8Buf.indent(b, line) == 4 {
                    let body = UTF8Buf.trim(b, .init(start: line.start + 4, end: line.end))
                    if body.count >= 2 && b[body.end - 1] == 58 {
                        let idSpan = UTF8Buf.Span(start: body.start, end: body.end - 1)
                        if UTF8Buf.isASCIIIdent(b, idSpan) { ids.insert(UTF8Buf.str(b, idSpan)) }
                    }
                }
            }
        }
        return ids
    }

    public static func cleanDefinition(scheme: String, definition: [String: String]) throws -> [(key: String, value: String)] {
        if let defId = definition["id"], defId != scheme { throw RimeKitError.invalidInput("皮肤定义和选择对不上") }
        let name = definition["name"] ?? scheme
        guard name.count <= 64 else { throw RimeKitError.invalidInput("皮肤定义里的 name 不是标量") }
        var cleaned: [(key: String, value: String)] = [("name", name)]
        for key in definition.keys.sorted() where key != "id" && key != "name" && !skipDefinitionKeys.contains(key) {
            guard SchemeCatalog.allowedDefinitionKeys.contains(key) else { throw RimeKitError.invalidInput("皮肤定义里有不认识的项 \(key)") }
            guard let value = definition[key], value.count <= 64 else { throw RimeKitError.invalidInput("皮肤定义里的 \(key) 不是标量") }
            cleaned.append((key, value))
        }
        return cleaned
    }

    public static func insertScheme(yaml: String, definition: ColorSchemeDefinition) throws -> String {
        try insertScheme(yaml: yaml, id: definition.id, fields: definition.yamlFields())
    }

    public static func insertScheme(yaml: String, id: String, fields: [(key: String, value: String)]) throws -> String {
        let validId = UTF8Buf.withBytes(id) { UTF8Buf.isASCIIIdent($0, .init(start: 0, end: $0.count)) }
        guard validId else { throw RimeKitError.invalidInput("皮肤 id 无效") }
        if schemeIDs(in: yaml).contains(id) { return yaml }

        var block: [UInt8] = []; block.reserveCapacity(256)
        UTF8Buf.appendLit(&block, "    "); block.append(contentsOf: id.utf8); block.append(58)
        let nameVal = fields.first(where: { $0.key == "name" })?.value ?? id
        UTF8Buf.appendLit(&block, "\n      name: "); appendYamlScalar(&block, nameVal)
        for (k, v) in fields where k != "name" && !skipDefinitionKeys.contains(k) {
            UTF8Buf.appendLit(&block, "\n      "); block.append(contentsOf: k.utf8); UTF8Buf.appendLit(&block, ": "); appendYamlScalar(&block, v)
        }

        return try UTF8Buf.withBytes(yaml) { b in
            var spans: [UTF8Buf.Span] = []; spans.reserveCapacity(48)
            UTF8Buf.forEachLine(b) { spans.append($0) }
            var out: [UInt8] = []; out.reserveCapacity(b.count + block.count + 32)
            if let presetIdx = spans.firstIndex(where: { UTF8Buf.indent(b, $0) == 2 && UTF8Buf.equals(b, UTF8Buf.trim(b, $0), "preset_color_schemes:") }) {
                var endIdx = presetIdx + 1
                while endIdx < spans.count && !UTF8Buf.isTopPatchChild(b, spans[endIdx]) { endIdx += 1 }
                while endIdx > presetIdx + 1 && UTF8Buf.trim(b, spans[endIdx - 1]).isEmpty { endIdx -= 1 }
                for i in 0..<spans.count {
                    if i == endIdx { out.append(10); out.append(contentsOf: block) }
                    if i > 0 { out.append(10) }
                    UTF8Buf.append(&out, b, spans[i])
                }
                if endIdx == spans.count { out.append(10); out.append(contentsOf: block) }
                return String(decoding: out, as: UTF8.self)
            }
            guard let patchIdx = spans.firstIndex(where: { UTF8Buf.indent(b, $0) == 0 && UTF8Buf.equals(b, UTF8Buf.trim(b, $0), "patch:") }) else {
                throw RimeKitError.patchFailed("找不到 patch")
            }
            for i in 0..<spans.count {
                if i > 0 { out.append(10) }
                UTF8Buf.append(&out, b, spans[i])
                if i == patchIdx { UTF8Buf.appendLit(&out, "\n  preset_color_schemes:\n"); out.append(contentsOf: block) }
            }
            return String(decoding: out, as: UTF8.self)
        }
    }

    public static func applyPatch(yaml: String, selection: PatchSelection) throws -> String {
        let darkScheme = selection.darkScheme ?? SchemeCatalog.darkSchemeId(for: selection.scheme)
        var next = yaml
        if let def = selection.definition {
            next = try insertScheme(yaml: next, definition: def)
        } else if let rawDef = selection.rawDefinition {
            next = try insertScheme(yaml: next, id: selection.scheme, fields: try cleanDefinition(scheme: selection.scheme, definition: rawDef))
        }
        if darkScheme != selection.scheme {
            if let darkDef = selection.darkDefinition {
                next = try insertScheme(yaml: next, definition: darkDef)
            } else if selection.definition != nil, let catalogDark = SchemeCatalog.scheme(id: darkScheme) {
                next = try insertScheme(yaml: next, definition: catalogDark)
            }
        }

        // Stack-small fixed update lists (max 8 keys) — zero Dictionary/Set allocations!
        var styleKeys: [(StaticString, String)] = [
            ("color_scheme", selection.scheme), ("color_scheme_dark", darkScheme),
            ("candidate_list_layout", selection.layout.rawValue),
            ("font_face", selection.font), ("label_font_face", selection.font),
        ]
        var schemeKeys: [(StaticString, String)] = [
            ("font_face", selection.font), ("label_font_face", selection.font),
            ("candidate_list_layout", selection.layout.rawValue),
            ("horizontal", selection.layout == .linear ? "true" : "false"),
        ]
        if let v = selection.style.inlinePreedit { let s = v ? "true" : "false"; styleKeys.append(("inline_preedit", s)); schemeKeys.append(("inline_preedit", s)) }
        if let v = selection.style.fontPoint { let s = String(v); styleKeys.append(("font_point", s)); schemeKeys.append(("font_point", s)) }
        if let v = selection.style.labelFontPoint { let s = String(v); styleKeys.append(("label_font_point", s)); schemeKeys.append(("label_font_point", s)) }

        var seenMask: UInt16 = 0
        return try UTF8Buf.withBytes(next) { b in
            try UTF8Buf.withBytes(selection.scheme) { targetB in
                try UTF8Buf.withBytes(darkScheme) { darkTargetB in
                    var out: [UInt8] = []; out.reserveCapacity(b.count + 256)
                    var patchInsertOffset: Int? = nil
                    var inPresets = false, inTarget = false, firstLine = true

                    UTF8Buf.forEachLine(b) { line in
                        if !firstLine { out.append(10) }; firstLine = false
                        let ind = UTF8Buf.indent(b, line)
                        if patchInsertOffset == nil && ind == 0 && UTF8Buf.equals(b, UTF8Buf.trim(b, line), "patch:") {
                            UTF8Buf.append(&out, b, line); patchInsertOffset = out.count; return
                        }
                        if inPresets {
                            if UTF8Buf.isTopPatchChild(b, line) { inPresets = false; inTarget = false }
                            else if ind == 4 {
                                let hdr = UTF8Buf.trim(b, .init(start: line.start + 4, end: line.end))
                                let idSpan = UTF8Buf.Span(start: hdr.start, end: max(hdr.start, hdr.end - 1))
                                inTarget = hdr.count >= 2 && b[hdr.end - 1] == 58 && (
                                    UTF8Buf.equalsBytes(b, idSpan, targetB) || UTF8Buf.equalsBytes(b, idSpan, darkTargetB)
                                )
                                UTF8Buf.append(&out, b, line); return
                            } else if inTarget && ind == 6, let colon = UTF8Buf.firstByte(b, line, 58) {
                                let kSpan = UTF8Buf.Span(start: line.start + 6, end: colon)
                                for (lit, val) in schemeKeys where UTF8Buf.equals(b, kSpan, lit) {
                                    appendReplacedLine(&out, b, line: line, colon: colon, newVal: val); return
                                }
                                UTF8Buf.append(&out, b, line); return
                            }
                        }
                        if !inPresets && ind == 2 {
                            let body = UTF8Buf.Span(start: line.start + 2, end: line.end)
                            if UTF8Buf.equals(b, UTF8Buf.trim(b, body), "preset_color_schemes:") { inPresets = true; UTF8Buf.append(&out, b, line); return }
                            if UTF8Buf.startsWith(b, body, "style/"), let colon = UTF8Buf.firstByte(b, body, 58) {
                                let kSpan = UTF8Buf.Span(start: body.start + 6, end: colon)
                                for i in 0..<styleKeys.count where (seenMask & (1 << i)) == 0 && UTF8Buf.equals(b, kSpan, styleKeys[i].0) {
                                    seenMask |= (1 << i)
                                    appendReplacedLine(&out, b, line: line, colon: colon, newVal: styleKeys[i].1); return
                                }
                            }
                        }
                        UTF8Buf.append(&out, b, line)
                    }

                    let fullMask: UInt16 = (1 << styleKeys.count) - 1
                    if seenMask != fullMask {
                        guard let insertAt = patchInsertOffset else { throw RimeKitError.patchFailed("找不到 patch") }
                        var ins: [UInt8] = []
                        for i in stride(from: styleKeys.count - 1, through: 0, by: -1) where (seenMask & (1 << i)) == 0 {
                            UTF8Buf.appendLit(&ins, "\n  style/"); UTF8Buf.appendLit(&ins, styleKeys[i].0); UTF8Buf.appendLit(&ins, ": "); appendYamlScalar(&ins, styleKeys[i].1)
                        }
                        out.insert(contentsOf: ins, at: insertAt)
                    }
                    return String(decoding: out, as: UTF8.self)
                }
            }
        }
    }

    @inline(__always)
    private static func appendReplacedLine(_ out: inout [UInt8], _ b: UnsafeBufferPointer<UInt8>, line: UTF8Buf.Span, colon: Int, newVal: String) {
        var wsEnd = colon + 1
        while wsEnd < line.end && (b[wsEnd] == 32 || b[wsEnd] == 9) { wsEnd += 1 }
        let (_, comment) = UTF8Buf.splitInlineComment(b, .init(start: wsEnd, end: line.end))
        UTF8Buf.append(&out, b, .init(start: line.start, end: wsEnd))
        appendYamlScalar(&out, newVal)
        UTF8Buf.append(&out, b, comment)
    }

    private static let previewStyleKeys: [StaticString] = [
        "font_face", "corner_radius", "border_height", "border_width", "text_orientation",
        "inline_preedit", "shadow_size", "candidate_list_layout", "horizontal", "line_spacing",
        "candidate_spacing", "hilited_corner_radius", "font_point", "label_font_point", "color_scheme", "color_scheme_dark",
    ]

    public static func previewInput(yaml: String, schemeId: String) -> PreviewInputResult {
        var style: [String: ScalarValue] = [:], scheme: [String: ScalarValue] = [:]
        var inPresets = false, inTarget = false
        UTF8Buf.withBytes(yaml) { b in
            UTF8Buf.withBytes(schemeId) { targetB in
                UTF8Buf.forEachLine(b) { line in
                    let ind = UTF8Buf.indent(b, line)
                    if inPresets {
                        if UTF8Buf.isTopPatchChild(b, line) { inPresets = false; inTarget = false }
                        else if ind == 4 {
                            let hdr = UTF8Buf.trim(b, .init(start: line.start + 4, end: line.end))
                            inTarget = hdr.count >= 2 && b[hdr.end - 1] == 58 && UTF8Buf.equalsBytes(b, .init(start: hdr.start, end: hdr.end - 1), targetB)
                            return
                        } else if inTarget && ind == 6, let colon = UTF8Buf.firstByte(b, line, 58) {
                            let kSpan = UTF8Buf.Span(start: line.start + 6, end: colon)
                            if UTF8Buf.isASCIIIdent(b, kSpan) { scheme[UTF8Buf.str(b, kSpan)] = parseScalarSpan(b, .init(start: colon + 1, end: line.end)) }
                            return
                        }
                    }
                    if !inPresets && ind == 2 {
                        let body = UTF8Buf.Span(start: line.start + 2, end: line.end)
                        if UTF8Buf.equals(b, UTF8Buf.trim(b, body), "preset_color_schemes:") { inPresets = true; return }
                        if UTF8Buf.startsWith(b, body, "style/"), let colon = UTF8Buf.firstByte(b, body, 58) {
                            let kSpan = UTF8Buf.Span(start: body.start + 6, end: colon)
                            for lit in previewStyleKeys where UTF8Buf.equals(b, kSpan, lit) {
                                let k = String(describing: lit)
                                if style[k] == nil { style[k] = parseScalarSpan(b, .init(start: colon + 1, end: line.end)) }
                                return
                            }
                        }
                    }
                }
            }
        }
        return PreviewInputResult(style: style, scheme: scheme)
    }

    public static func applyMenu(yaml: String, pageSize: Int) throws -> String {
        guard (1...9).contains(pageSize) else { throw RimeKitError.invalidInput("候选数要在 1 到 9") }
        return try UTF8Buf.withBytes(yaml) { b in
            var out: [UInt8] = []; out.reserveCapacity(b.count + 8)
            var found = false, firstLine = true
            UTF8Buf.forEachLine(b) { line in
                if !firstLine { out.append(10) }; firstLine = false
                if !found {
                    let ind = UTF8Buf.indent(b, line)
                    let body = UTF8Buf.Span(start: line.start + ind, end: line.end)
                    let kLen = UTF8Buf.startsWith(b, body, "\"menu/page_size\":") ? 17 : (UTF8Buf.startsWith(b, body, "menu/page_size:") ? 15 : 0)
                    if kLen > 0 {
                        var p = body.start + kLen
                        while p < line.end && (b[p] == 32 || b[p] == 9) { p += 1 }
                        var d = p
                        while d < line.end && b[d] >= 48 && b[d] <= 57 { d += 1 }
                        if d > p {
                            found = true
                            UTF8Buf.append(&out, b, .init(start: line.start, end: p))
                            out.append(UInt8(48 + pageSize))
                            UTF8Buf.append(&out, b, .init(start: d, end: line.end))
                            return
                        }
                    }
                }
                UTF8Buf.append(&out, b, line)
            }
            guard found else { throw RimeKitError.patchFailed("找不到 menu/page_size") }
            return String(decoding: out, as: UTF8.self)
        }
    }

    public static func parsePageSize(from defaultYaml: String) -> Int? {
        var found: Int? = nil
        UTF8Buf.withBytes(defaultYaml) { b in
            UTF8Buf.forEachLine(b) { line in
                guard found == nil else { return }
                let body = UTF8Buf.Span(start: line.start + UTF8Buf.indent(b, line), end: line.end)
                let kLen = UTF8Buf.startsWith(b, body, "\"menu/page_size\":") ? 17 : (UTF8Buf.startsWith(b, body, "menu/page_size:") ? 15 : 0)
                guard kLen > 0 else { return }
                let rest = UTF8Buf.trim(b, .init(start: body.start + kLen, end: line.end))
                var val = 0, cnt = 0
                for i in rest.start..<rest.end {
                    let c = b[i]; guard c >= 48 && c <= 57 else { break }
                    val = val * 10 + Int(c - 48); cnt += 1
                }
                if cnt > 0 { found = val }
            }
        }
        return found
    }
}
