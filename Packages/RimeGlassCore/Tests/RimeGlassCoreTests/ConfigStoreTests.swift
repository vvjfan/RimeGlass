import XCTest
@testable import RimeGlassCore

final class ConfigStoreTests: XCTestCase {
    func testFrontendConfigStoreAtomicRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("RimeGlassTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let configURL = tmpDir.appendingPathComponent("config.json")
        let store = FrontendConfigStore()

        var config = FrontendConfig.default
        config.appearance.glassMaterialStyle = .clear
        config.appearance.fontSize = 18
        config.autoSpaceEnabled = false

        try store.save(config, to: configURL)
        let loaded = store.load(from: configURL)
        XCTAssertEqual(loaded, config)
    }

    func testRimeYamlPatcherPreservesHandwrittenCommentsAndKeys() {
        let existing = """
        # My handwritten personal config
        patch:
          # Keep this custom shortcut
          "key_binder/select_first_character": "bracketleft"
        """

        let updated = RimeYamlPatcher.applyManagedPatch(
            existingYaml: existing,
            managedEntries: [
                ("menu/page_size", "7"),
                ("schema_list/@0/schema", "rime_ice")
            ]
        )

        XCTAssertTrue(updated.contains("# My handwritten personal config"))
        XCTAssertTrue(updated.contains("# Keep this custom shortcut"))
        XCTAssertTrue(updated.contains("\"key_binder/select_first_character\": \"bracketleft\""))
        XCTAssertTrue(updated.contains(RimeYamlPatcher.beginMarker))
        XCTAssertTrue(updated.contains("\"menu/page_size\": 7"))

        // Second pass replaces only the managed block cleanly
        let secondPass = RimeYamlPatcher.applyManagedPatch(
            existingYaml: updated,
            managedEntries: [("menu/page_size", "9")]
        )
        XCTAssertFalse(secondPass.contains("\"menu/page_size\": 7"))
        XCTAssertTrue(secondPass.contains("\"menu/page_size\": 9"))
        XCTAssertTrue(secondPass.contains("# Keep this custom shortcut"))
    }

    func testModelManifestDecodesJSON() throws {
        let json = """
        {
          "version": 1,
          "models": [
            {
              "id": "octagram",
              "displayName": "八股文语法模型",
              "filename": "zh-hans-t-essay-bgw.gram",
              "downloadURL": "https://example.com/model.gram",
              "sha256": "abc123",
              "sizeBytes": 50331648,
              "license": "LGPL-3.0",
              "kind": "octagram"
            }
          ]
        }
        """
        let manifest = try JSONDecoder().decode(ModelManifest.self, from: Data(json.utf8))
        XCTAssertEqual(manifest.version, 1)
        XCTAssertEqual(manifest.models.first?.kind, .octagram)
    }
}
