import Foundation
import XCTest
@testable import RimeKitCore

/// Deterministic seeded PRNG (SplitMix64) for reproducible property-based tests.
private struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) { self.state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func int(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(next() % span)
    }
    mutating func bool() -> Bool { (next() & 1) == 1 }
    mutating func pick<T>(_ arr: [T]) -> T { arr[int(in: 0...(arr.count - 1))] }
}

final class PropertyAndInvariantTests: XCTestCase {

    // MARK: - Property 1: yamlScalar / parseScalar Round-Trip (Counterexample #1A/1B/1C)

    func testPropertyYamlScalarParseScalarRoundTrip() {
        var rng = SeededRNG(seed: 0xC0DE_0001)
        let pieces = [
            "PingFang SC", "LXGW WenKai", "霞鹜臻楷 Slab GB", "Font #1", "Name # with # hashes",
            "Quote\"Inside", "Back\\Slash", "Mix\\\"Both", "EndsWith\\", " Leading", "Trailing ",
            "a/b+c-d_e.f", "中文 字体 123", "My \"Quoted\" #2 Font",
        ]
        for _ in 0..<200 {
            let count = rng.int(in: 1...3)
            var s = ""
            for i in 0..<count {
                if i > 0 { s += rng.pick([" ", " #", "\\", "\"", "_"]) }
                s += rng.pick(pieces)
            }
            // Exclude bare YAML bool/number literals which parseScalar intentionally types as .bool/.number
            if s == "true" || s == "false" || Double(s) != nil { continue }
            let encoded = PanelPatcher.yamlScalar(s)
            let decoded = PanelPatcher.parseScalar(encoded)
            XCTAssertEqual(decoded.stringValue, s, "Round-trip failed for \(s.debugDescription) -> \(encoded)")
        }
    }

    // MARK: - Property 2: applyPatch Idempotence, Comment Preservation, CRLF, Missing preset_color_schemes, Scoped Lookup

    func testPropertyApplyPatchIdempotenceAndInvariants() throws {
        var rng = SeededRNG(seed: 0xC0DE_0002)
        let fonts = ["PingFang SC", "LXGW WenKai", "LXGW ZhenKai Slab GB", "Font #2", "Kaiti SC", "Songti SC"]
        let layouts: [CandidateLayout] = [.stacked, .linear]

        for trial in 0..<200 {
            let scheme = rng.pick(SchemeCatalog.all) // includes win10 with candidate_spacing: 18!
            let layout = rng.pick(layouts)
            let font = rng.pick(fonts)
            let fp = rng.int(in: 10...28)
            let lfp = rng.int(in: 8...24)
            let inline = rng.bool()
            let useCRLF = rng.bool()
            let includePresetsBlock = rng.bool()
            let includeDecoyBlock = rng.bool()

            let nl = useCRLF ? "\r\n" : "\n"
            var lines = [
                "patch:",
                "  style/color_scheme: macos_dark # keep-scheme-comment",
                "  style/font_face: \"Old #1\" # keep-font-comment",
            ]
            if includeDecoyBlock {
                // Counterexample #3: 4-space block outside preset_color_schemes with same id as target scheme!
                lines += [
                    "  app_options:",
                    "    \(scheme.id):",
                    "      font_face: \"DO_NOT_TOUCH\"",
                ]
            }
            if includePresetsBlock {
                lines += [
                    "  preset_color_schemes:",
                    "    macos_dark:",
                    "      name: 深色",
                ]
            }
            let yaml = lines.joined(separator: nl) + nl
            let sel = PatchSelection(
                scheme: scheme.id, layout: layout, font: font,
                style: StyleOverrides(inlinePreedit: inline, fontPoint: fp, labelFontPoint: lfp),
                definition: scheme
            )

            let once = try PanelPatcher.applyPatch(yaml: yaml, selection: sel)
            let twice = try PanelPatcher.applyPatch(yaml: once, selection: sel)

            // Invariant A: Strictly idempotent
            XCTAssertEqual(twice, once, "applyPatch not idempotent on trial \(trial) (\(scheme.id))")

            // Invariant B: Comments preserved verbatim
            XCTAssertTrue(once.contains("# keep-scheme-comment"), "Lost scheme comment on trial \(trial)")
            XCTAssertTrue(once.contains("# keep-font-comment"), "Lost font comment on trial \(trial)")

            // Invariant C: Decoy 4-space block outside preset_color_schemes is untouched
            if includeDecoyBlock {
                XCTAssertTrue(once.contains("      font_face: \"DO_NOT_TOUCH\""), "Mutated decoy block on trial \(trial)")
            }

            // Invariant D: previewInput reads back every patched value accurately
            let preview = PanelPatcher.previewInput(yaml: once, schemeId: scheme.id)
            XCTAssertEqual(preview.style["color_scheme"]?.stringValue, scheme.id)
            XCTAssertEqual(preview.style["candidate_list_layout"]?.stringValue, layout.rawValue)
            XCTAssertEqual(preview.style["font_face"]?.stringValue, font)
            XCTAssertEqual(preview.style["font_point"]?.intValue, fp)
            XCTAssertEqual(preview.style["label_font_point"]?.intValue, lfp)
            XCTAssertEqual(preview.style["inline_preedit"]?.boolValue, inline)
            XCTAssertTrue(PanelPatcher.schemeIDs(in: once).contains(scheme.id))
        }
    }

    // MARK: - Property 3: applyMenu / parsePageSize Round-Trip & Bounds

    func testPropertyApplyMenuRoundTripAndLineInvariance() throws {
        var rng = SeededRNG(seed: 0xC0DE_0003)
        for _ in 0..<150 {
            let quoted = rng.bool()
            let initial = rng.int(in: 1...9)
            let target = rng.int(in: 1...9)
            let nl = rng.bool() ? "\r\n" : "\n"
            let key = quoted ? "\"menu/page_size\"" : "menu/page_size"
            let yaml = ["patch:", "  schema_list:", "    - schema: luna_pinyin", "  \(key): \(initial) # comment"].joined(separator: nl)

            let updated = try PanelPatcher.applyMenu(yaml: yaml, pageSize: target)
            let updatedTwice = try PanelPatcher.applyMenu(yaml: updated, pageSize: target)
            XCTAssertEqual(updatedTwice, updated)
            XCTAssertEqual(PanelPatcher.parsePageSize(from: updated), target)
            XCTAssertTrue(updated.contains("# comment"))
            XCTAssertEqual(updated.split(separator: "\n").count, 4)
        }
        for invalid in [-5, 0, 10, 99] {
            XCTAssertThrowsError(try PanelPatcher.applyMenu(yaml: "patch:\n  \"menu/page_size\": 5\n", pageSize: invalid))
        }
    }

    // MARK: - Property 4: PresetPatcher Algebra, Sole-Schema Safety & Inline Comments (Counterexample #4)

    func testPropertyPresetPatcherAlgebraAndSafety() throws {
        var rng = SeededRNG(seed: 0xC0DE_0004)
        let extraSchemas = ["luna_pinyin", "double_pinyin", "wubi86", "terra_pinyin", "cangjie5"]
        for _ in 0..<150 {
            let other = rng.pick(extraSchemas)
            let base = "patch:\n  schema_list:\n    - schema: \(other)\n  \"menu/page_size\": 8\n"
            let en1 = try PresetPatcher.enableSchema(yaml: base, schemaId: RimeIceInfo.id)
            let en2 = try PresetPatcher.enableSchema(yaml: en1, schemaId: RimeIceInfo.id)
            XCTAssertEqual(en1, en2, "enableSchema must be idempotent")
            XCTAssertTrue(PresetPatcher.presetStatus(files: ["default.custom.yaml": en1]).ice)

            let dis = try PresetPatcher.disableSchema(yaml: en1, schemaId: RimeIceInfo.id)
            XCTAssertFalse(PresetPatcher.presetStatus(files: ["default.custom.yaml": dis]).ice)
            XCTAssertTrue(dis.contains("- schema: \(other)"))

            // Sole schema must ALWAYS refuse disable
            let sole = "patch:\n  schema_list:\n    - schema: rime_ice # sole\n"
            XCTAssertThrowsError(try PresetPatcher.disableSchema(yaml: sole, schemaId: RimeIceInfo.id))
        }

        // Counterexample #4: inline comment on wanxiang language line
        let withComment = "patch:\n  grammar:\n    language: wanxiang-lts-zh-hans # LTS\n"
        XCTAssertTrue(PresetPatcher.presetStatus(files: ["rime_ice.custom.yaml": withComment]).wanxiang)
        let g1 = try PresetPatcher.applyGrammar(yaml: "patch:\n")
        let g2 = try PresetPatcher.applyGrammar(yaml: g1)
        XCTAssertEqual(g1, g2, "applyGrammar must be idempotent")
    }

    // MARK: - Property 5: RimeInstaller.iceAction Safety Invariant (Counterexample #6)

    func testPropertyIceActionNeverOverwritesProtectedOrTraversalPaths() {
        var rng = SeededRNG(seed: 0xC0DE_0005)
        let forbiddenPaths = [
            "", "/etc/passwd", "../evil.yaml", "a/../b.yaml", "./.git/config", "sub/.git/HEAD",
            ".github/workflows/ci.yml", "others/foo.yaml", "build/default.yaml", "a\\b.yaml", "a\0b.yaml",
            "squirrel.custom.yaml", "default.custom.yaml", "rime_ice.custom.yaml", "user.yaml", "installation.yaml",
            "foo/bar.custom.yaml", "wanxiang-lts-zh-hans.gram", "sub/model.gram", ".gitignore", "LICENSE", "README.md",
        ]
        for p in forbiddenPaths {
            XCTAssertEqual(RimeInstaller.iceAction(relativePath: p, exists: false), .skip, "Must skip \(p)")
            XCTAssertEqual(RimeInstaller.iceAction(relativePath: p, exists: true), .skip, "Must skip \(p)")
        }
        let keepFiles = ["custom_phrase.txt", "squirrel.yaml", "weasel.yaml"]
        for k in keepFiles {
            XCTAssertEqual(RimeInstaller.iceAction(relativePath: k, exists: true), .skip)
            XCTAssertEqual(RimeInstaller.iceAction(relativePath: k, exists: false), .add)
        }
        let safeDirs = ["cn_dicts", "en_dicts", "lua", "opencc"]
        for _ in 0..<200 {
            let rel = "\(rng.pick(safeDirs))/f_\(rng.int(in: 1...999)).dict.yaml"
            XCTAssertEqual(RimeInstaller.iceAction(relativePath: rel, exists: false), .add)
            XCTAssertEqual(RimeInstaller.iceAction(relativePath: rel, exists: true), .replace)
        }
    }

    // MARK: - Property 6: RGBAColor.parseRimeHex Bijection

    func testPropertyRGBAColorParseRimeHexBijection() {
        var rng = SeededRNG(seed: 0xC0DE_0006)
        for _ in 0..<200 {
            let r = rng.int(in: 0...255), g = rng.int(in: 0...255), b = rng.int(in: 0...255), a = rng.int(in: 0...255)
            let bgr = String(format: "0x%02X%02X%02X", b, g, r)
            let c6 = RGBAColor.parseRimeHex(bgr)
            XCTAssertNotNil(c6)
            XCTAssertEqual(c6!.r, Double(r) / 255.0, accuracy: 1e-9)
            XCTAssertEqual(c6!.g, Double(g) / 255.0, accuracy: 1e-9)
            XCTAssertEqual(c6!.b, Double(b) / 255.0, accuracy: 1e-9)
            XCTAssertEqual(c6!.a, 1.0, accuracy: 1e-9)

            let abgr = String(format: "0x%02X%02X%02X%02X", a, b, g, r)
            let c8 = RGBAColor.parseRimeHex(abgr)
            XCTAssertNotNil(c8)
            XCTAssertEqual(c8!.r, Double(r) / 255.0, accuracy: 1e-9)
            XCTAssertEqual(c8!.g, Double(g) / 255.0, accuracy: 1e-9)
            XCTAssertEqual(c8!.b, Double(b) / 255.0, accuracy: 1e-9)
            XCTAssertEqual(c8!.a, Double(a) / 255.0, accuracy: 1e-9)
        }
        for bad in ["", "0x", "0x123456789", "0xGGGGGG", "not-hex"] {
            XCTAssertNil(RGBAColor.parseRimeHex(bad))
        }
    }

    // MARK: - Property 7: RimeStore Transactional Rollback & Diff Prefix Symmetry

    func testPropertyRimeStoreRollbackAndDiffSymmetry() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rimekit-prop-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let origSq = "patch:\n  style/color_scheme: macos_dark\n"
        let origDef = "patch:\n  schema_list:\n    - schema: luna_pinyin\n  \"menu/page_size\": 8\n"
        try origSq.write(to: dir.appendingPathComponent("squirrel.custom.yaml"), atomically: true, encoding: .utf8)
        try origDef.write(to: dir.appendingPathComponent("default.custom.yaml"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("build"), withIntermediateDirectories: true)
        try "bad".write(to: dir.appendingPathComponent("build/default.yaml"), atomically: true, encoding: .utf8)

        final class Counter: @unchecked Sendable { var n = 0 }
        let counter = Counter()
        let store = RimeStore(userDir: dir, deployer: { _ in
            counter.n += 1
            if counter.n == 1 { throw RimeKitError.deployFailed("simulated failure") }
        })

        XCTAssertThrowsError(try store.applyAppearance(
            scheme: "win10", layout: .linear, font: "PingFang SC", pageSize: 5, definition: SchemeCatalog.scheme(id: "win10")
        ))
        // Invariant: byte-for-byte rollback, build/default.yaml deleted, log untouched
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("squirrel.custom.yaml"), encoding: .utf8), origSq)
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("default.custom.yaml"), encoding: .utf8), origDef)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("build/default.yaml").path))
        XCTAssertTrue(store.loadLog().isEmpty)

        // Diff prefix symmetry
        let diff = RimeStore.diffLines(name: "f.yaml", before: .data(Data("a\nb\n".utf8)), after: .data(Data("a\nc\n".utf8)))
        XCTAssertEqual(diff, ["f.yaml", "-b", "+c"])
    }
}
