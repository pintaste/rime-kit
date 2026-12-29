import XCTest
@testable import RimeKitCore

final class SchemeCatalogTests: XCTestCase {
    func testAllBuiltInSchemesPresent() {
        XCTAssertEqual(SchemeCatalog.all.count, 27)
        let ids = SchemeCatalog.all.map(\.id)
        XCTAssertEqual(Set(ids).count, 27)
        XCTAssertEqual(ids.first, "macos_light")
        XCTAssertEqual(ids.last, "nord_dark")
        XCTAssertNotNil(SchemeCatalog.scheme(id: "liquid_glass_light"))
        XCTAssertNotNil(SchemeCatalog.scheme(id: "liquid_glass_dark"))
        XCTAssertNotNil(SchemeCatalog.scheme(id: "liquid_glass_frost_light"))
        XCTAssertNotNil(SchemeCatalog.scheme(id: "liquid_glass_frost_dark"))
        XCTAssertNotNil(SchemeCatalog.scheme(id: "win10"))
        XCTAssertNotNil(SchemeCatalog.scheme(id: "solarized_dark"))
        XCTAssertNotNil(SchemeCatalog.scheme(id: "starcraft"))
    }

    func testWin10HasCandidateSpacing18() {
        let win10 = SchemeCatalog.scheme(id: "win10")
        XCTAssertNotNil(win10)
        XCTAssertEqual(win10?.candidateSpacing, 18)
        XCTAssertEqual(win10?.cornerRadius, 0)
        XCTAssertEqual(win10?.hilitedLabelColor, "0xffffff")

        let fields = Dictionary(uniqueKeysWithValues: win10!.yamlFields())
        XCTAssertEqual(fields["candidate_spacing"], "18")
        XCTAssertEqual(fields["name"], "win10")
        XCTAssertNil(fields["id"])
    }

    func testMacOSSchemesExcludeMetadataFromYamlFields() {
        let light = SchemeCatalog.scheme(id: "macos_light")!
        XCTAssertEqual(light.badge, "浅色方案")
        XCTAssertEqual(light.labelStyle, "dot")
        let keys = Set(light.yamlFields().map(\.key))
        XCTAssertFalse(keys.contains("id"))
        XCTAssertFalse(keys.contains("now"))
        XCTAssertFalse(keys.contains("badge"))
        XCTAssertFalse(keys.contains("labelStyle"))
    }

    func testBGRAndABGRColorParser() {
        // 0xBBGGRR: B=0xF9 (249), G=0x95 (149), R=0x63 (99), A=255
        let orange = RGBAColor.parseRimeHex("0xF99563")!
        XCTAssertEqual(orange.r, 0x63 / 255.0, accuracy: 0.001)
        XCTAssertEqual(orange.g, 0x95 / 255.0, accuracy: 0.001)
        XCTAssertEqual(orange.b, 0xF9 / 255.0, accuracy: 0.001)
        XCTAssertEqual(orange.a, 1.0, accuracy: 0.001)

        // 0xAABBGGRR: A=0x26 (38), B=0x00, G=0x00, R=0x00
        let darkBg = RGBAColor.parseRimeHex("0x26000000")!
        XCTAssertEqual(darkBg.r, 0.0, accuracy: 0.001)
        XCTAssertEqual(darkBg.g, 0.0, accuracy: 0.001)
        XCTAssertEqual(darkBg.b, 0.0, accuracy: 0.001)
        XCTAssertEqual(darkBg.a, 0x26 / 255.0, accuracy: 0.001)

        // Lowercase and without 0x prefix
        let green = RGBAColor.parseRimeHex("32a14c")!
        XCTAssertEqual(green.r, 0x4c / 255.0, accuracy: 0.001)
        XCTAssertEqual(green.g, 0xa1 / 255.0, accuracy: 0.001)
        XCTAssertEqual(green.b, 0x32 / 255.0, accuracy: 0.001)

        // Invalid inputs
        XCTAssertNil(RGBAColor.parseRimeHex(""))
        XCTAssertNil(RGBAColor.parseRimeHex("0xZZZZZZ"))
        XCTAssertNil(RGBAColor.parseRimeHex("0x123456789"))
    }

    func testAllSchemesHaveValidColorsHighlightsAndCornerRadii() {
        for s in SchemeCatalog.all {
            let back = s.backColor.flatMap(RGBAColor.parseRimeHex)
            XCTAssertNotNil(back, "\(s.id) must have valid backColor")
            let hiBg = s.hilitedCandidateBackColor.flatMap(RGBAColor.parseRimeHex)
            XCTAssertNotNil(hiBg, "\(s.id) must define hilitedCandidateBackColor")
            let hiText = s.hilitedCandidateTextColor.flatMap(RGBAColor.parseRimeHex)
            XCTAssertNotNil(hiText, "\(s.id) must define hilitedCandidateTextColor")
            XCTAssertNotNil(s.hilitedCornerRadius, "\(s.id) must define hilitedCornerRadius")
            if let cr = s.cornerRadius, let hcr = s.hilitedCornerRadius {
                XCTAssertLessThanOrEqual(hcr, cr, "\(s.id) hilitedCornerRadius should not exceed cornerRadius")
            }
            for (name, hex) in [
                ("borderColor", s.borderColor), ("textColor", s.textColor),
                ("candidateTextColor", s.candidateTextColor), ("labelColor", s.labelColor),
                ("commentTextColor", s.commentTextColor), ("hilitedBackColor", s.hilitedBackColor),
                ("hilitedCandidateLabelColor", s.hilitedCandidateLabelColor),
                ("hilitedLabelColor", s.hilitedLabelColor), ("hilitedCommentTextColor", s.hilitedCommentTextColor),
            ] where hex != nil {
                XCTAssertNotNil(RGBAColor.parseRimeHex(hex!), "\(s.id).\(name) invalid hex: \(hex!)")
            }
        }
    }

    func testIsDarkSurfaceClassificationForTrickySchemes() {
        func isDark(_ id: String) -> Bool {
            let s = SchemeCatalog.scheme(id: id)!
            let back = RGBAColor.parseRimeHex(s.backColor!)!
            let text = s.candidateTextColor.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 0, g: 0, b: 0)
            return RGBAColor.isDarkSurface(back: back, text: text)
        }
        XCTAssertTrue(isDark("starcraft"))
        XCTAssertFalse(isDark("nord_light"))
        XCTAssertTrue(isDark("nord_dark"))
        XCTAssertTrue(isDark("macos_dark"))
        XCTAssertFalse(isDark("macos_light"))
        XCTAssertFalse(isDark("liquid_glass_light"))
        XCTAssertTrue(isDark("liquid_glass_dark"))
        XCTAssertFalse(isDark("liquid_glass_frost_light"))
        XCTAssertTrue(isDark("liquid_glass_frost_dark"))
        XCTAssertFalse(isDark("my"))
        XCTAssertTrue(isDark("my_dark"))
    }

    func testDarkSchemePairing() {
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "my"), "my_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "macos_light"), "macos_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "liquid_glass_light"), "liquid_glass_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "liquid_glass_frost_light"), "liquid_glass_frost_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "wechat_light"), "wechat_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "mac_light"), "mac_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "nord_light"), "nord_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "my_dark"), "my_dark")
        XCTAssertEqual(SchemeCatalog.darkSchemeId(for: "win10"), "win10")
    }
}
