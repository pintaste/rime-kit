import XCTest
@testable import RimeKitCore

final class PresetPatcherTests: XCTestCase {
    func testEnableAndDisableSchemaPreservesExistingSchemasAndPageSize() throws {
        let yaml = [
            "patch:",
            "  # 方案列表",
            "  schema_list:",
            "    - schema: luna_pinyin",
            "",
            #"  "menu/page_size": 8"#,
            "",
        ].joined(separator: "\n")

        let next = try PresetPatcher.enableSchema(yaml: yaml, schemaId: RimeIceInfo.id)
        XCTAssertTrue(next.contains("    - schema: luna_pinyin"))
        XCTAssertTrue(next.contains("    - schema: rime_ice"))
        XCTAssertTrue(next.contains(#"  "menu/page_size": 8"#))
        // Idempotent
        XCTAssertEqual(try PresetPatcher.enableSchema(yaml: next, schemaId: RimeIceInfo.id), next)

        let off = try PresetPatcher.disableSchema(yaml: next, schemaId: RimeIceInfo.id)
        XCTAssertTrue(off.contains("    - schema: luna_pinyin"))
        XCTAssertFalse(off.contains("rime_ice"))
        XCTAssertTrue(off.contains(#"  "menu/page_size": 8"#))

        XCTAssertThrowsError(
            try PresetPatcher.disableSchema(yaml: "patch:\n  schema_list:\n    - schema: rime_ice\n", schemaId: RimeIceInfo.id)
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("只有雾凇"))
        }
    }

    func testApplyGrammarOnlyChangesGrammarAndTargetTranslatorKeys() throws {
        let yaml = [
            "patch:",
            "  grammar:",
            "    language: amz-v2n3m1-zh-hans",
            "    collocation_max_length: 5",
            "    collocation_min_length: 2",
            "  translator/contextual_suggestions: true",
            "  translator/max_homophones: 7",
            "  translator/max_homographs: 7",
            "",
        ].joined(separator: "\n")

        let next = try PresetPatcher.applyGrammar(yaml: yaml)
        XCTAssertTrue(next.contains("    language: wanxiang-lts-zh-hans"))
        XCTAssertTrue(next.contains("    collocation_max_length: 6"))
        XCTAssertTrue(next.contains("    collocation_min_length: 3"))
        XCTAssertTrue(next.contains("    collocation_penalty: -14"))
        XCTAssertTrue(next.contains("    non_collocation_penalty: -6"))
        XCTAssertTrue(next.contains("    weak_collocation_penalty: -100"))
        XCTAssertTrue(next.contains("    rear_penalty: -20"))
        XCTAssertTrue(next.contains("  translator/contextual_suggestions: false"))
        XCTAssertTrue(next.contains("  translator/max_homophones: 8"))
        XCTAssertTrue(next.contains("  translator/max_homographs: 7"))
        XCTAssertFalse(next.contains("amz-v2n3m1"))
    }

    func testApplyPresetsAndConstants() throws {
        XCTAssertEqual(WanxiangModelInfo.expectedBytes, 418_078_764)
        XCTAssertEqual(WanxiangModelInfo.file, "wanxiang-lts-zh-hans.gram")
        XCTAssertEqual(RimeIceInfo.repo, "iDvel/rime-ice")

        let files = [
            "default.custom.yaml": "patch:\n  schema_list:\n    - schema: luna_pinyin\n",
            "rime_ice.custom.yaml": "patch:\n  grammar:\n    language: amz-v2n3m1-zh-hans\n  translator/max_homographs: 7\n",
        ]
        let applied = try PresetPatcher.applyPresets(files: files, ice: true, wanxiang: true)
        XCTAssertTrue(applied["rime_ice.custom.yaml"]!.contains("language: wanxiang-lts-zh-hans"))
        XCTAssertTrue(applied["default.custom.yaml"]!.contains("schema: rime_ice"))
        XCTAssertTrue(applied["default.custom.yaml"]!.contains("schema: luna_pinyin"))
    }

    func testPresetStatusDetection() throws {
        let off = PresetPatcher.presetStatus(files: [
            "default.custom.yaml": "patch:\n  schema_list:\n    - schema: luna_pinyin\n",
            "rime_ice.custom.yaml": "patch:\n  grammar:\n    language: amz-v2n3m1-zh-hans\n",
        ])
        XCTAssertFalse(off.ice)
        XCTAssertFalse(off.wanxiang)

        let applied = try PresetPatcher.applyPresets(
            files: [
                "default.custom.yaml": "patch:\n  schema_list:\n    - schema: luna_pinyin\n",
                "rime_ice.custom.yaml": "patch:\n  grammar:\n    language: amz-v2n3m1-zh-hans\n",
            ],
            ice: true,
            wanxiang: true
        )
        let on = PresetPatcher.presetStatus(files: applied)
        XCTAssertTrue(on.ice)
        XCTAssertTrue(on.wanxiang)
    }

    func testSchemaWithInlineCommentCountsAsEnabled() throws {
        let yaml = "patch:\n  schema_list:\n    - schema: rime_ice # 常用\n"
        XCTAssertTrue(PresetPatcher.presetStatus(files: ["default.custom.yaml": yaml]).ice)
        XCTAssertEqual(try PresetPatcher.enableSchema(yaml: yaml, schemaId: "rime_ice"), yaml)
        XCTAssertThrowsError(try PresetPatcher.disableSchema(yaml: yaml, schemaId: "rime_ice")) { error in
            XCTAssertTrue(error.localizedDescription.contains("只有雾凇"))
        }
    }
}
