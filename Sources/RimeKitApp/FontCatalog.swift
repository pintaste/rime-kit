import AppKit
import CoreText
import Foundation

struct FontOption: Identifiable, Hashable, Sendable {
    let id, familyName, displayName: String
    let isCurated: Bool
    init(familyName: String, displayName: String? = nil, isCurated: Bool = false) {
        self.id = familyName; self.familyName = familyName; self.displayName = displayName ?? familyName; self.isCurated = isCurated
    }
}

enum FontCatalog {
    static let curated: [FontOption] = [
        .init(familyName: "LXGW ZhenKai Slab GB", displayName: "霞鹜臻楷 Slab GB", isCurated: true),
        .init(familyName: "LXGW WenKai", displayName: "霞鹜文楷", isCurated: true),
        .init(familyName: "PingFang SC", displayName: "苹方", isCurated: true),
        .init(familyName: "Kaiti SC", displayName: "楷体", isCurated: true),
        .init(familyName: "Songti SC", displayName: "宋体", isCurated: true),
        .init(familyName: "Xingkai SC", displayName: "行楷", isCurated: true),
    ]

    private static let previewFallbacks: [String: [String]] = [
        "LXGW ZhenKai Slab GB": ["LXGW ZhenKai Slab GB", "霞鹜臻楷 Slab GB", "PingFang SC"],
        "LXGW WenKai": ["LXGW WenKai", "霞鹜文楷", "PingFang SC"],
        "PingFang SC": ["PingFang SC", "Hiragino Sans GB"],
        "Kaiti SC": ["Kaiti SC", "STKaiti", "PingFang SC"],
        "Songti SC": ["Songti SC", "STSong", "PingFang SC"],
        "Xingkai SC": ["Xingkai SC", "STXingkai", "PingFang SC"],
    ]

    static func detectInstalledCJKFonts() -> [FontOption] {
        let curatedSet = Set(curated.map(\.familyName))
        var chars: [UniChar] = [0x4E2D, 0x56FD], glyphs: [CGGlyph] = [0, 0]
        return NSFontManager.shared.availableFontFamilies.compactMap { family -> FontOption? in
            guard !family.hasPrefix("."), !curatedSet.contains(family),
                  let f = NSFont(name: family, size: 16) ?? NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 16),
                  CTFontGetGlyphsForCharacters(f as CTFont, &chars, &glyphs, 2), glyphs[0] != 0, glyphs[1] != 0 else { return nil }
            let loc = NSFontManager.shared.localizedName(forFamily: family, face: nil)
            return FontOption(familyName: family, displayName: (loc.isEmpty || loc == family) ? family : "\(loc) (\(family))")
        }.sorted { $0.displayName.localizedCompare($1.displayName) == .orderedAscending }
    }

    static func allOptions(installedCJK: [FontOption], currentFont: String?) -> [FontOption] {
        var opts = curated, seen = Set(curated.map(\.familyName))
        if let cur = currentFont?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty, seen.insert(cur).inserted {
            opts.append(FontOption(familyName: cur, displayName: "\(cur)（当前配置）"))
        }
        for f in installedCJK where seen.insert(f.familyName).inserted { opts.append(f) }
        return opts
    }

    static func resolveNSFont(named family: String, size: CGFloat) -> NSFont {
        for name in (previewFallbacks[family] ?? [family, "PingFang SC", "Hiragino Sans GB"]) {
            if let f = NSFont(name: name, size: size) ?? NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: size) { return f }
        }
        return .systemFont(ofSize: size)
    }
}
