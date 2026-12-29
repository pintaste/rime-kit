import Foundation

public struct RGBAColor: Equatable, Hashable, Sendable {
    public let r, g, b, a: Double
    public init(r: Double, g: Double, b: Double, a: Double = 1.0) { self.r = r; self.g = g; self.b = b; self.a = a }

    /// ITU-R BT.709 relative luminance in `[0, 1]`.
    public var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    /// Determines whether a panel should use a dark backdrop.
    /// Uses background luminance when sufficiently opaque; falls back to text luminance for transparent/vibrancy skins.
    public static func isDarkSurface(back: RGBAColor, text: RGBAColor) -> Bool {
        back.a >= 0.35 ? back.luminance < 0.5 : text.luminance > 0.5
    }

    /// Zero-allocation UTF-8 parser for Rime BGR (`0xBBGGRR`) or ABGR (`0xAABBGGRR`) hex colors.
    public static func parseRimeHex(_ hex: String) -> RGBAColor? {
        let bytes = Array(hex.utf8)
        var start = 0, end = bytes.count
        while start < end && (bytes[start] == 32 || bytes[start] == 9 || bytes[start] == 10 || bytes[start] == 13) { start += 1 }
        while end > start && (bytes[end - 1] == 32 || bytes[end - 1] == 9 || bytes[end - 1] == 10 || bytes[end - 1] == 13) { end -= 1 }
        if end - start >= 2 && bytes[start] == 48 && (bytes[start + 1] == 120 || bytes[start + 1] == 88) { start += 2 }
        let len = end - start
        guard len >= 1 && len <= 8 else { return nil }
        var val: UInt64 = 0
        for i in start..<end {
            let c = bytes[i]
            let digit: UInt64
            if c >= 48 && c <= 57 { digit = UInt64(c - 48) }
            else if c >= 65 && c <= 70 { digit = UInt64(c - 55) }
            else if c >= 97 && c <= 102 { digit = UInt64(c - 87) }
            else { return nil }
            val = (val << 4) | digit
        }
        let aByte: UInt64 = len > 6 ? ((val >> 24) & 0xFF) : 255
        let bByte = (val >> 16) & 0xFF
        let gByte = (val >> 8) & 0xFF
        let rByte = val & 0xFF
        return RGBAColor(r: Double(rByte) / 255.0, g: Double(gByte) / 255.0, b: Double(bByte) / 255.0, a: Double(aByte) / 255.0)
    }
}

public struct ColorSchemeDefinition: Identifiable, Equatable, Hashable, Sendable {
    public let id, name: String
    public let badge, labelStyle: String?
    public let cornerRadius, hilitedCornerRadius, borderWidth, borderHeight, fontPoint, labelFontPoint, lineSpacing, candidateSpacing, shadowSize: Double?
    public let fontFace, labelFontFace, candidateListLayout, textOrientation: String?
    public let inlinePreedit: Bool?
    public let backColor, borderColor, textColor, candidateTextColor, labelColor, commentTextColor: String?
    public let hilitedBackColor, hilitedCandidateBackColor, hilitedCandidateTextColor, hilitedCandidateLabelColor, hilitedLabelColor, hilitedCommentTextColor: String?

    public init(
        id: String, name: String, badge: String? = nil, labelStyle: String? = nil,
        cornerRadius: Double? = nil, hilitedCornerRadius: Double? = nil, borderWidth: Double? = nil, borderHeight: Double? = nil,
        fontPoint: Double? = nil, labelFontPoint: Double? = nil, lineSpacing: Double? = nil, candidateSpacing: Double? = nil, shadowSize: Double? = nil,
        fontFace: String? = nil, labelFontFace: String? = nil, candidateListLayout: String? = nil, inlinePreedit: Bool? = nil, textOrientation: String? = nil,
        backColor: String? = nil, borderColor: String? = nil, textColor: String? = nil, candidateTextColor: String? = nil, labelColor: String? = nil, commentTextColor: String? = nil,
        hilitedBackColor: String? = nil, hilitedCandidateBackColor: String? = nil, hilitedCandidateTextColor: String? = nil,
        hilitedCandidateLabelColor: String? = nil, hilitedLabelColor: String? = nil, hilitedCommentTextColor: String? = nil
    ) {
        self.id = id; self.name = name; self.badge = badge; self.labelStyle = labelStyle
        self.cornerRadius = cornerRadius; self.hilitedCornerRadius = hilitedCornerRadius; self.borderWidth = borderWidth; self.borderHeight = borderHeight
        self.fontPoint = fontPoint; self.labelFontPoint = labelFontPoint; self.lineSpacing = lineSpacing; self.candidateSpacing = candidateSpacing; self.shadowSize = shadowSize
        self.fontFace = fontFace; self.labelFontFace = labelFontFace; self.candidateListLayout = candidateListLayout; self.inlinePreedit = inlinePreedit; self.textOrientation = textOrientation
        self.backColor = backColor; self.borderColor = borderColor; self.textColor = textColor; self.candidateTextColor = candidateTextColor; self.labelColor = labelColor; self.commentTextColor = commentTextColor
        self.hilitedBackColor = hilitedBackColor; self.hilitedCandidateBackColor = hilitedCandidateBackColor; self.hilitedCandidateTextColor = hilitedCandidateTextColor
        self.hilitedCandidateLabelColor = hilitedCandidateLabelColor; self.hilitedLabelColor = hilitedLabelColor; self.hilitedCommentTextColor = hilitedCommentTextColor
    }

    private static func fmt(_ v: Double) -> String { v.rounded(.towardZero) == v ? String(Int(v)) : String(v) }

    public func yamlFields() -> [(key: String, value: String)] {
        var f: [(String, String)] = [("name", name)]
        func add(_ k: String, _ v: Double?) { if let v { f.append((k, Self.fmt(v))) } }
        func add(_ k: String, _ v: String?) { if let v { f.append((k, v)) } }
        add("corner_radius", cornerRadius); add("hilited_corner_radius", hilitedCornerRadius)
        add("border_width", borderWidth); add("border_height", borderHeight)
        add("font_point", fontPoint); add("label_font_point", labelFontPoint)
        add("line_spacing", lineSpacing); add("candidate_spacing", candidateSpacing); add("shadow_size", shadowSize)
        add("font_face", fontFace); add("label_font_face", labelFontFace); add("candidate_list_layout", candidateListLayout)
        if let v = inlinePreedit { f.append(("inline_preedit", v ? "true" : "false")) }
        add("text_orientation", textOrientation)
        add("back_color", backColor); add("border_color", borderColor); add("text_color", textColor)
        add("candidate_text_color", candidateTextColor); add("label_color", labelColor); add("comment_text_color", commentTextColor)
        add("hilited_back_color", hilitedBackColor); add("hilited_candidate_back_color", hilitedCandidateBackColor)
        add("hilited_candidate_text_color", hilitedCandidateTextColor); add("hilited_candidate_label_color", hilitedCandidateLabelColor)
        add("hilited_label_color", hilitedLabelColor); add("hilited_comment_text_color", hilitedCommentTextColor)
        return f
    }

    public func toDictionary() -> [String: String] {
        var d: [String: String] = ["id": id]
        for (k, v) in yamlFields() { d[k] = v }
        return d
    }

    public var isDark: Bool {
        let back = backColor.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 1, g: 1, b: 1)
        let text = candidateTextColor.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 0, g: 0, b: 0)
        return RGBAColor.isDarkSurface(back: back, text: text)
    }
}

public enum SchemeCatalog {
    public static let allowedDefinitionKeys: Set<String> = [
        "name", "back_color", "border_color", "text_color", "candidate_text_color", "label_color", "comment_text_color",
        "hilited_back_color", "hilited_candidate_back_color", "hilited_candidate_text_color", "hilited_candidate_label_color",
        "hilited_label_color", "hilited_comment_text_color", "corner_radius", "hilited_corner_radius", "border_height",
        "border_width", "font_point", "label_font_point", "font_face", "label_font_face", "line_spacing",
        "candidate_spacing", "shadow_size", "candidate_list_layout", "inline_preedit", "text_orientation",
    ]

    public static let all: [ColorSchemeDefinition] = [
        .init(id: "macos_light", name: "macOS 浅色", badge: "浅色方案", labelStyle: "dot", cornerRadius: 12.5, hilitedCornerRadius: 8, borderWidth: 0, borderHeight: -2, fontPoint: 16, labelFontPoint: 12, backColor: "0xB0FFFFFF", candidateTextColor: "0x000000", labelColor: "0x80000000", hilitedCandidateBackColor: "0xF99563", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "macos_dark", name: "macOS 深色", badge: "当前", labelStyle: "dot", cornerRadius: 12.5, hilitedCornerRadius: 8, borderWidth: 0, borderHeight: -2, fontPoint: 16, labelFontPoint: 12, backColor: "0x26000000", candidateTextColor: "0xE6FFFFFF", labelColor: "0x80FFFFFF", hilitedCandidateBackColor: "0xFDDFD0", hilitedCandidateTextColor: "0x000000", hilitedCandidateLabelColor: "0x000000", hilitedCommentTextColor: "0x99000000"),
        .init(id: "liquid_glass_light", name: "液态玻璃浅色", labelStyle: "dot", cornerRadius: 15, hilitedCornerRadius: 11, borderWidth: 2, borderHeight: -3, fontPoint: 16, labelFontPoint: 12, lineSpacing: 6, backColor: "0x4DFCF8F5", textColor: "0xD140332B", candidateTextColor: "0xEB211914", labelColor: "0x9475665C", commentTextColor: "0x8585756B", hilitedBackColor: "0x24FF840A", hilitedCandidateBackColor: "0xD9FF840A", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xD9FFFFFF", hilitedCommentTextColor: "0xBFFFFFFF"),
        .init(id: "liquid_glass_dark", name: "液态玻璃深色", labelStyle: "dot", cornerRadius: 15, hilitedCornerRadius: 11, borderWidth: 2, borderHeight: -3, fontPoint: 16, labelFontPoint: 12, lineSpacing: 6, backColor: "0x401E1613", textColor: "0xCCFAF3EE", candidateTextColor: "0xF2FCF7F4", labelColor: "0x85F2E9E2", commentTextColor: "0x75E6D8CF", hilitedBackColor: "0x33FF902E", hilitedCandidateBackColor: "0xD1FF902E", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xD9FFFFFF", hilitedCommentTextColor: "0xC7FFFFFF"),
        .init(id: "liquid_glass_frost_light", name: "纯晶玻璃浅色", labelStyle: "dot", cornerRadius: 15, hilitedCornerRadius: 11, borderWidth: 2, borderHeight: -3, fontPoint: 16, labelFontPoint: 12, lineSpacing: 6, backColor: "0x38FCF8F5", textColor: "0xCC40332B", candidateTextColor: "0xE0211914", labelColor: "0x8C75665C", commentTextColor: "0x8085756B", hilitedBackColor: "0x73FFFFFF", hilitedCandidateBackColor: "0xD9FFFFFF", hilitedCandidateTextColor: "0x1C140F", hilitedCandidateLabelColor: "0xA61C140F", hilitedCommentTextColor: "0x8C1C140F"),
        .init(id: "liquid_glass_frost_dark", name: "纯晶玻璃深色", labelStyle: "dot", cornerRadius: 15, hilitedCornerRadius: 11, borderWidth: 2, borderHeight: -3, fontPoint: 16, labelFontPoint: 12, lineSpacing: 6, backColor: "0x331E1613", textColor: "0xC7FAF3EE", candidateTextColor: "0xE0FCF7F4", labelColor: "0x80F2E9E2", commentTextColor: "0x70E6D8CF", hilitedBackColor: "0x24FFFFFF", hilitedCandidateBackColor: "0x38FFFFFF", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xC7FFFFFF", hilitedCommentTextColor: "0xA6FFFFFF"),
        .init(id: "my", name: "扁平明／Flat Light", cornerRadius: 15, hilitedCornerRadius: 11, borderWidth: -3, borderHeight: -5, fontPoint: 16, labelFontPoint: 12, lineSpacing: 4, backColor: "0x00FFFFFF", candidateTextColor: "0xB3000000", labelColor: "0xBB333333", commentTextColor: "0x80333333", hilitedCandidateBackColor: "0xDDFFFFFF", hilitedCandidateTextColor: "0x000000", hilitedCandidateLabelColor: "0x000000", hilitedCommentTextColor: "0xBF333333"),
        .init(id: "my_dark", name: "扁平暗／Flat Dark", cornerRadius: 15, hilitedCornerRadius: 11, borderWidth: -3, borderHeight: -5, fontPoint: 16, labelFontPoint: 12, lineSpacing: 4, backColor: "0x00000000", candidateTextColor: "0xE6FFFFFF", labelColor: "0xBBBBBBBB", commentTextColor: "0x80BBBBBB", hilitedCandidateBackColor: "0xDDD75A00", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "wechat_light", name: "微信键盘浅色", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 12, backColor: "0xFFFFFF", candidateTextColor: "0x333333", labelColor: "0x888888", commentTextColor: "0x999999", hilitedCandidateBackColor: "0x75B100", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "wechat_dark", name: "微信键盘深色", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 12, backColor: "0x2e2925", candidateTextColor: "0xe9e9ea", labelColor: "0x999999", commentTextColor: "0x999999", hilitedCandidateBackColor: "0x75B100", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "mac_light", name: "Mac浅色", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 13, backColor: "0xFFFFFF", textColor: "0x424242", candidateTextColor: "0x3c3c3c", labelColor: "0x999999", commentTextColor: "0x999999", hilitedBackColor: "0xD75A00", hilitedCandidateBackColor: "0xD75A00", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "mac_dark", name: "Mac深色", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 13, backColor: "0x252a2e", borderColor: "0x050505", candidateTextColor: "0xe9e9ea", labelColor: "0x999999", commentTextColor: "0x999999", hilitedBackColor: "0xD75A00", hilitedCandidateBackColor: "0xD75A00", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "mac_green", name: "Mac绿", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 13, backColor: "0xFFFFFF", candidateTextColor: "0x3c3c3c", labelColor: "0x999999", commentTextColor: "0x999999", hilitedCandidateBackColor: "0x32A14C", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "mac_orange", name: "Mac橙", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 13, backColor: "0xFFFFFF", candidateTextColor: "0x3c3c3c", labelColor: "0x999999", commentTextColor: "0x999999", hilitedCandidateBackColor: "0x0E6BD8", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "mac_blue", name: "Mac浅蓝", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 13, lineSpacing: 8, backColor: "0xFFFFFF", candidateTextColor: "0x3c3c3c", labelColor: "0x999999", commentTextColor: "0x999999", hilitedBackColor: "0xF8AA4D", hilitedCandidateBackColor: "0xF8AA4D", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "psionics", name: "幽能", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, backColor: "0x444444", candidateTextColor: "0xeeeeee", commentTextColor: "0x808080", hilitedCandidateBackColor: "0xd4bc00", hilitedCandidateTextColor: "0xfafafa", hilitedCandidateLabelColor: "0xfafafa", hilitedCommentTextColor: "0x444444"),
        .init(id: "win10", name: "win10", cornerRadius: 0, hilitedCornerRadius: 0, borderWidth: 10, borderHeight: 8, fontPoint: 17, labelFontPoint: 16, candidateSpacing: 18, backColor: "0xffffff", candidateTextColor: "0x000000", labelColor: "0x888888", commentTextColor: "0x888888", hilitedCandidateBackColor: "0xcc8f29", hilitedCandidateTextColor: "0xffffff", hilitedCandidateLabelColor: "0xffffff", hilitedLabelColor: "0xffffff", hilitedCommentTextColor: "0xffffff"),
        .init(id: "solarized_rock", name: "日光石", cornerRadius: 6, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 15, backColor: "0x362b00", candidateTextColor: "0x969483", commentTextColor: "0xc098a12a", hilitedCandidateBackColor: "0x8236d3", hilitedCandidateTextColor: "0xffffff", hilitedCandidateLabelColor: "0xfafafa", hilitedCommentTextColor: "0xE6FFFFFF"),
        .init(id: "solarized_dark", name: "夜光石", cornerRadius: 6, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 15, backColor: "0xf0352A0A", borderColor: "0xf02A1F00", candidateTextColor: "0x989F52", labelColor: "0xCC8947", commentTextColor: "0x289989", hilitedCandidateBackColor: "0xD7E8ED", hilitedCandidateTextColor: "0x3942CB", hilitedCandidateLabelColor: "0x2566C6", hilitedCommentTextColor: "0x8144C2"),
        .init(id: "apathy", name: "冷漠", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 17, labelFontPoint: 12, backColor: "0xFFFFFF", candidateTextColor: "0x333333", labelColor: "0x888888", commentTextColor: "0x999999", hilitedCandidateBackColor: "0xFFF0E4", hilitedCandidateTextColor: "0xEE6E00", hilitedCandidateLabelColor: "0xEE6E00", hilitedCommentTextColor: "0xB38040"),
        .init(id: "google", name: "谷歌", cornerRadius: 6, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 15, backColor: "0xFFFFFF", borderColor: "0xE2E2E2", candidateTextColor: "0x000000", commentTextColor: "0x6D6D6D", hilitedCandidateBackColor: "0xCE7539", hilitedCandidateTextColor: "0xffffff", hilitedCandidateLabelColor: "0xfafafa", hilitedCommentTextColor: "0xEBC6B0"),
        .init(id: "milan", name: "米兰", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, lineSpacing: 8, backColor: "0xFFFFFF", candidateTextColor: "0x333333", labelColor: "0x888888", commentTextColor: "0x999999", hilitedCandidateBackColor: "0xF5803B", hilitedCandidateTextColor: "0xFFFFFF", hilitedCandidateLabelColor: "0xFFFFFF", hilitedCommentTextColor: "0xD9FFFFFF"),
        .init(id: "ink", name: "墨池", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, backColor: "0xeeffffff", candidateTextColor: "0x000000", commentTextColor: "0x5a5a5a", hilitedCandidateBackColor: "0xcc000000", hilitedCandidateTextColor: "0xffffff", hilitedCandidateLabelColor: "0xffffff", hilitedCommentTextColor: "0xCCCCCC"),
        .init(id: "purity", name: "纯洁", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, backColor: "0x444444", candidateTextColor: "0xeeeeee", commentTextColor: "0x808080", hilitedCandidateBackColor: "0xfafafa", hilitedCandidateTextColor: "0x000000", hilitedCandidateLabelColor: "0x000000", hilitedCommentTextColor: "0x666666"),
        .init(id: "starcraft", name: "星际争霸", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, backColor: "0xee000000", borderColor: "0x1010a0", candidateTextColor: "0x30bb55", commentTextColor: "0x1010d0", hilitedCandidateBackColor: "0x182818", hilitedCandidateTextColor: "0x70ffaf", hilitedCandidateLabelColor: "0x70ffaf", hilitedCommentTextColor: "0x4040ff"),
        .init(id: "nord_light", name: "北方浅色", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, backColor: "0xF4EFEC", candidateTextColor: "0x52423B", labelColor: "0x6A564C", commentTextColor: "0x6A564C", hilitedCandidateBackColor: "0xE9DED8", hilitedCandidateTextColor: "0x40342E", hilitedCandidateLabelColor: "0xAC815E", hilitedCommentTextColor: "0x6A564C"),
        .init(id: "nord_dark", name: "北方深色", cornerRadius: 5, hilitedCornerRadius: 5, borderWidth: 6, borderHeight: 4, fontPoint: 16, labelFontPoint: 14, backColor: "0x473A33", candidateTextColor: "0xF5D887", commentTextColor: "0xE6B687", hilitedCandidateBackColor: "0x5D4C43", hilitedCandidateTextColor: "0xC0E077", hilitedCandidateLabelColor: "0xC0E077", hilitedCommentTextColor: "0xE6B687"),
    ]

    private static let byId: [String: ColorSchemeDefinition] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private static let darkCounterparts: [String: String] = [
        "macos_light": "macos_dark",
        "liquid_glass_light": "liquid_glass_dark",
        "liquid_glass_frost_light": "liquid_glass_frost_dark",
        "my": "my_dark",
        "wechat_light": "wechat_dark",
        "mac_light": "mac_dark",
        "nord_light": "nord_dark",
    ]

    public static func scheme(id: String) -> ColorSchemeDefinition? { byId[id] }

    public static func darkSchemeId(for schemeId: String) -> String { darkCounterparts[schemeId] ?? schemeId }
}
