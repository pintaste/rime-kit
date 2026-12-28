import XCTest
@testable import RimeKitCore

final class PanelPatcherTests: XCTestCase {
    func testSchemeInheritsGlobalFontWhenOmitted() {
        let panel = PanelPatcher.resolvePanel(
            style: [
                "font_face": .string("LXGW ZhenKai Slab GB"),
                "corner_radius": .number(12.5),
                "border_height": .number(-3),
                "border_width": .number(0),
            ],
            scheme: [
                "name": .string("macOS 深色"),
                "back_color": .string("0x26000000"),
            ]
        )
        XCTAssertEqual(panel.fontFace, "LXGW ZhenKai Slab GB")
    }

    func testSchemeFontOverridesGlobalFont() {
        let panel = PanelPatcher.resolvePanel(
            style: ["font_face": .string("LXGW ZhenKai Slab GB")],
            scheme: ["font_face": .string("PingFang SC")]
        )
        XCTAssertEqual(panel.fontFace, "PingFang SC")
    }

    func testEdgeInsetAddsBorderAndCornerWithNegativeInward() {
        let panel = PanelPatcher.resolvePanel(
            style: [
                "corner_radius": .number(12.5),
                "border_height": .number(-3),
                "border_width": .number(0),
            ],
            scheme: [:]
        )
        XCTAssertEqual(panel.edgeInset, EdgeInset(width: 12.5, height: 9.5))
    }

    func testVerticalOrientationSwapsEdgeInsetDimensions() {
        let panel = PanelPatcher.resolvePanel(
            style: [
                "corner_radius": .number(12.5),
                "border_height": .number(-3),
                "border_width": .number(0),
                "text_orientation": .string("vertical"),
            ],
            scheme: [:]
        )
        XCTAssertEqual(panel.edgeInset, EdgeInset(width: 9.5, height: 12.5))
    }

    func testInlinePreeditHidesPreeditLine() {
        let panel = PanelPatcher.resolvePanel(
            style: ["inline_preedit": .bool(true)],
            scheme: [:]
        )
        XCTAssertFalse(panel.showPreedit)
    }

    func testShadowOnlyOnHighlightNotPanel() {
        let panel = PanelPatcher.resolvePanel(
            style: ["shadow_size": .number(2)],
            scheme: [:]
        )
        XCTAssertEqual(panel.highlightShadow, 2)
        XCTAssertEqual(panel.panelShadow, 0)
    }

    func testApplyPatchPairsDarkColorSchemeForLightSchemes() throws {
        let yaml = [
            "patch:",
            "  style/color_scheme: macos_dark",
            "  style/color_scheme_dark: macos_dark",
            "  show_notifications_when: appropriate",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "wechat_light", layout: .stacked, font: "LXGW ZhenKai Slab GB")
        )
        XCTAssertTrue(next.contains("\n  style/color_scheme: wechat_light\n"))
        XCTAssertTrue(next.contains("\n  style/color_scheme_dark: wechat_dark\n"))
        XCTAssertTrue(next.contains("\n  show_notifications_when: appropriate\n"))

        let standalone = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "win10", layout: .linear, font: "PingFang SC")
        )
        XCTAssertTrue(standalone.contains("\n  style/color_scheme: win10\n"))
        XCTAssertTrue(standalone.contains("\n  style/color_scheme_dark: win10\n"))
    }

    func testApplyPatchInsertsPairedDarkSchemeDefinitionWhenMissing() throws {
        let yaml = [
            "patch:",
            "  style/color_scheme: macos_dark",
            "  style/color_scheme_dark: macos_dark",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "my", layout: .linear, font: "LXGW WenKai", definition: SchemeCatalog.scheme(id: "my"))
        )
        XCTAssertTrue(next.contains("\n  style/color_scheme: my\n"))
        XCTAssertTrue(next.contains("\n  style/color_scheme_dark: my_dark\n"))
        let ids = PanelPatcher.schemeIDs(in: next)
        XCTAssertTrue(ids.contains("my"))
        XCTAssertTrue(ids.contains("my_dark"))
    }

    func testApplyPatchSupportsCustomMixedLightAndDarkSchemes() throws {
        let yaml = [
            "patch:",
            "  style/color_scheme: macos_light",
            "  style/color_scheme_dark: macos_dark",
            "  preset_color_schemes:",
            "    my:",
            "      candidate_list_layout: linear",
            "    wechat_dark:",
            "      candidate_list_layout: linear",
            "    macos_dark:",
            "      candidate_list_layout: linear",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(
                scheme: "my", darkScheme: "wechat_dark", layout: .stacked, font: "LXGW WenKai",
                definition: SchemeCatalog.scheme(id: "my"), darkDefinition: SchemeCatalog.scheme(id: "wechat_dark")
            )
        )
        XCTAssertTrue(next.contains("\n  style/color_scheme: my\n"))
        XCTAssertTrue(next.contains("\n  style/color_scheme_dark: wechat_dark\n"))
        XCTAssertTrue(next.contains("    my:\n      candidate_list_layout: stacked"))
        XCTAssertTrue(next.contains("    wechat_dark:\n      candidate_list_layout: stacked"))
        XCTAssertTrue(next.contains("    macos_dark:\n      candidate_list_layout: linear"))

        let parsed = PanelPatcher.previewInput(yaml: next, schemeId: "my")
        XCTAssertEqual(parsed.style["color_scheme"]?.stringValue, "my")
        XCTAssertEqual(parsed.style["color_scheme_dark"]?.stringValue, "wechat_dark")
    }

    func testApplyPatchWritesLayoutAndFont() throws {
        let yaml = [
            "patch:",
            "  style/candidate_list_layout: stacked",
            #"  style/font_face: "LXGW ZhenKai Slab GB""#,
            #"  style/label_font_face: "LXGW ZhenKai Slab GB""#,
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "macos_dark", layout: .linear, font: "LXGW WenKai")
        )
        XCTAssertTrue(next.contains("\n  style/candidate_list_layout: linear\n"))
        XCTAssertTrue(next.contains("\n  style/font_face: \"LXGW WenKai\"\n"))
        XCTAssertTrue(next.contains("\n  style/label_font_face: \"LXGW WenKai\"\n"))
    }

    func testApplyPatchUpdatesSelectedAndPairedDarkSchemeFontPreservingComments() throws {
        let yaml = [
            "patch:",
            #"  style/font_face: "PingFang SC""#,
            "  preset_color_schemes:",
            "    wechat_light:",
            "      font_face: PingFangSC # 候选词字体",
            "    wechat_dark:",
            "      font_face: PingFangSC # 候选词字体",
            "    mac_dark:",
            "      font_face: PingFangSC # 候选词字体",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "wechat_light", layout: .stacked, font: "LXGW WenKai")
        )
        XCTAssertTrue(next.contains("    wechat_light:\n      font_face: \"LXGW WenKai\" # 候选词字体"))
        XCTAssertTrue(next.contains("    wechat_dark:\n      font_face: \"LXGW WenKai\" # 候选词字体"))
        XCTAssertTrue(next.contains("    mac_dark:\n      font_face: PingFangSC # 候选词字体"))
    }

    func testSchemeLayoutOverridesGlobalLayout() {
        let panel = PanelPatcher.resolvePanel(
            style: ["candidate_list_layout": .string("stacked")],
            scheme: ["candidate_list_layout": .string("linear")]
        )
        XCTAssertEqual(panel.layout, .linear)
    }

    func testApplyPatchUpdatesSelectedAndPairedDarkSchemeLayout() throws {
        let yaml = [
            "patch:",
            "  style/candidate_list_layout: stacked",
            "  preset_color_schemes:",
            "    my:",
            "      candidate_list_layout: linear",
            "    my_dark:",
            "      candidate_list_layout: linear",
            "    macos_dark:",
            "      candidate_list_layout: linear",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "my", layout: .stacked, font: "PingFang SC")
        )
        XCTAssertTrue(next.contains("    my:\n      candidate_list_layout: stacked"))
        XCTAssertTrue(next.contains("    my_dark:\n      candidate_list_layout: stacked"))
        XCTAssertTrue(next.contains("    macos_dark:\n      candidate_list_layout: linear"))
    }

    func testPreviewInputParsesStyleAndSchemeWithComments() {
        let yaml = [
            "patch:",
            #"  style/font_face: "LXGW WenKai""#,
            "  style/corner_radius: 12.5",
            "  style/border_height: -3",
            "  style/border_width: 0",
            "  style/inline_preedit: true",
            "  style/shadow_size: 2",
            "  style/candidate_list_layout: stacked",
            "  style/line_spacing: 10",
            "  preset_color_schemes:",
            "    wechat_light:",
            "      font_face: PingFangSC # 候选词字体",
            "      back_color: 0xFFFFFF",
            "    wechat_dark:",
            "      font_face: PingFangSC",
            "",
        ].joined(separator: "\n")

        let light = PanelPatcher.previewInput(yaml: yaml, schemeId: "wechat_light")
        let panel = PanelPatcher.resolvePanel(style: light.style, scheme: light.scheme)
        XCTAssertEqual(panel.fontFace, "PingFangSC")
        XCTAssertEqual(panel.edgeInset, EdgeInset(width: 12.5, height: 9.5))
        XCTAssertFalse(panel.showPreedit)
        XCTAssertEqual(panel.highlightShadow, 2)
        XCTAssertEqual(panel.lineSpacing, 10)
        XCTAssertEqual(light.scheme["back_color"], .string("0xFFFFFF"))
        XCTAssertEqual(PanelPatcher.previewInput(yaml: yaml, schemeId: "wechat_dark").scheme["font_face"], .string("PingFangSC"))
    }

    func testApplyMenuUpdatesPageSizePreservingOtherLines() throws {
        let yaml = [
            "patch:",
            "  schema_list:",
            "    - schema: rime_ice",
            #"  "menu/page_size": 8"#,
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyMenu(yaml: yaml, pageSize: 5)
        XCTAssertTrue(next.contains(#"  "menu/page_size": 5"#))
        XCTAssertTrue(next.contains("    - schema: rime_ice"))
    }

    func testApplyMenuNoOpWhenUnchangedAndThrowsWhenMissing() throws {
        let yaml = "patch:\n  \"menu/page_size\": 9\n"
        XCTAssertEqual(try PanelPatcher.applyMenu(yaml: yaml, pageSize: 9), yaml)
        XCTAssertThrowsError(try PanelPatcher.applyMenu(yaml: "patch:\n", pageSize: 5)) { error in
            XCTAssertTrue(error.localizedDescription.contains("找不到 menu/page_size"))
        }
    }

    func testApplyPatchWritesInlinePreeditAndFontPoints() throws {
        let yaml = [
            "patch:",
            "  style/inline_preedit: true",
            "  style/font_point: 16",
            "  style/label_font_point: 12",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(
                scheme: "macos_dark",
                layout: .linear,
                font: "PingFang SC",
                style: StyleOverrides(inlinePreedit: false, fontPoint: 18, labelFontPoint: 14)
            )
        )
        XCTAssertTrue(next.contains("\n  style/inline_preedit: false\n"))
        XCTAssertTrue(next.contains("\n  style/font_point: 18\n"))
        XCTAssertTrue(next.contains("\n  style/label_font_point: 14\n"))
    }

    func testApplyPatchInsertsMissingStyleKeys() throws {
        let yaml = [
            "patch:",
            "  show_notifications_when: appropriate",
            "",
        ].joined(separator: "\n")

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(
                scheme: "macos_dark",
                layout: .linear,
                font: "PingFang SC",
                style: StyleOverrides(fontPoint: 18)
            )
        )
        XCTAssertTrue(next.contains("\n  style/candidate_list_layout: linear\n"))
        XCTAssertTrue(next.contains("\n  style/font_face: \"PingFang SC\"\n"))
        XCTAssertTrue(next.contains("\n  style/font_point: 18\n"))
        XCTAssertTrue(next.contains("\n  show_notifications_when: appropriate\n"))
    }

    func testApplyPatchPreservesInlineCommentOnStyle() throws {
        let yaml = "patch:\n  style/font_point: 16 # 字号\n"
        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(
                scheme: "macos_dark",
                layout: .linear,
                font: "PingFang SC",
                style: StyleOverrides(fontPoint: 18)
            )
        )
        XCTAssertTrue(next.contains("\n  style/font_point: 18 # 字号\n"))
    }

    func testInsertSchemeWhenMissingPresetColorSchemesSection() throws {
        let yaml = "patch:\n  style/font_point: 16\n"
        XCTAssertEqual(PanelPatcher.schemeIDs(in: yaml), [])

        let def = ColorSchemeDefinition(
            id: "macos_dark",
            name: "macOS 深色",
            cornerRadius: 12.5,
            backColor: "0x26000000",
            candidateTextColor: "0xE6FFFFFF"
        )
        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "macos_dark", layout: .stacked, font: "PingFang SC", definition: def)
        )
        XCTAssertTrue(next.contains("\n  preset_color_schemes:\n"))
        XCTAssertTrue(next.contains("\n    macos_dark:\n"))
        XCTAssertTrue(next.contains("\n      name: \"macOS 深色\"\n"))
        XCTAssertTrue(next.contains("\n      back_color: 0x26000000\n"))
        XCTAssertEqual(PanelPatcher.previewInput(yaml: next, schemeId: "macos_dark").scheme["back_color"], .string("0x26000000"))
        XCTAssertEqual(PanelPatcher.schemeIDs(in: next), ["macos_dark"])
    }

    func testWin10CandidateSpacingAllowedAndInserted() throws {
        let yaml = "patch:\n  style/font_point: 16\n"
        let win10 = SchemeCatalog.scheme(id: "win10")!
        let cleaned = try PanelPatcher.cleanDefinition(scheme: "win10", definition: win10.toDictionary())
        XCTAssertTrue(cleaned.contains(where: { $0.key == "candidate_spacing" && $0.value == "18" }))

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "win10", layout: .linear, font: "PingFang SC", definition: win10)
        )
        XCTAssertTrue(next.contains("      candidate_spacing: 18"))
        XCTAssertEqual(PanelPatcher.previewInput(yaml: next, schemeId: "win10").scheme["candidate_spacing"], .number(18))
        let resolved = PanelPatcher.resolvePanel(style: [:], scheme: PanelPatcher.previewInput(yaml: next, schemeId: "win10").scheme)
        XCTAssertEqual(resolved.candidateSpacing, 18)
    }

    func testLegacyHorizontalKeyResolvedAndPatchedPerScheme() throws {
        let yaml = [
            "patch:",
            "  style/candidate_list_layout: linear",
            "  preset_color_schemes:",
            "    mac_blue:",
            "      horizontal: false # 竖排",
            "    milan:",
            "      horizontal: false",
            "",
        ].joined(separator: "\n")

        let before = PanelPatcher.previewInput(yaml: yaml, schemeId: "mac_blue")
        XCTAssertEqual(PanelPatcher.resolvePanel(style: before.style, scheme: before.scheme).layout, .stacked)

        let next = try PanelPatcher.applyPatch(
            yaml: yaml,
            selection: PatchSelection(scheme: "mac_blue", layout: .linear, font: "PingFang SC")
        )
        XCTAssertTrue(next.contains("    mac_blue:\n      horizontal: true # 竖排"))
        XCTAssertTrue(next.contains("    milan:\n      horizontal: false"))
        let after = PanelPatcher.previewInput(yaml: next, schemeId: "mac_blue")
        XCTAssertEqual(PanelPatcher.resolvePanel(style: after.style, scheme: after.scheme).layout, .linear)
    }
}
