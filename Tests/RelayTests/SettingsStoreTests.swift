import Foundation
import RelayCore

private func tempDir() -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("relay-tests-\(UUID().uuidString)", isDirectory: true)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

func settingsStoreTests() {
    t.run("upgradePreservesListOrderAndPinsOnlyVisibleDestinations") {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let legacy = #"{"schemaVersion":2,"browserOrder":["B","A"],"primaryBrowserID":"A","hiddenBrowserIDs":["C"],"rules":[{"id":"103ED045-3BD5-4857-BF6F-818E932BB440","kind":"domainExact","pattern":"example.org","browserID":"A"}]}"#
        try Data(legacy.utf8).write(to: dir.appendingPathComponent("settings.json"))
        let store = SettingsStore(directory: dir)
        var settings = store.settings
        t.expect(!settings.compactPicker && settings.pinnedIDs.isEmpty)
        t.expect(settings.rules.first?.pattern == "example.org")
        t.expect(settings.browserOrder == ["B", "A"])
        settings.compactPicker = true
        for id in ["A", "C", "missing", "chrome-profile-Profile 1"] { settings.togglePin(id) }
        let visible = ["B", "A", "chrome-incognito", "chrome-profile-Profile 1"]
        t.expect(settings.favoritesFirst(visible, id: \.self) == ["A", "chrome-profile-Profile 1", "B", "chrome-incognito"])
        t.expect(settings.browserOrder == ["B", "A"] && settings.primaryBrowserID == "A")
        t.expect(settings.hiddenBrowserIDs == ["C"])
        t.expect(store.replace(settings))
        t.expect(SettingsStore(directory: dir).settings == settings)
        settings.togglePin("A")
        settings.togglePin("chrome-profile-Profile 1")
        t.expect(settings.favoritesFirst(visible, id: \.self) == visible)
    }

    t.run("ruleEditorValidatesEachMatchType") {
        for kind in Rule.Kind.allCases {
            t.expect(!Rule(kind: kind, pattern: "  ", browserID: "A").hasValidPattern)
        }
        for kind in [Rule.Kind.domainExact, .domainAndSubdomains] {
            t.expect(!Rule(kind: kind, pattern: "https://example.org/page", browserID: "A").hasValidPattern)
            t.expect(Rule(kind: kind, pattern: "example.org", browserID: "A").hasValidPattern)
        }
        t.expect(Rule(kind: .sourceApp, pattern: "com.example.sender", browserID: "A").hasValidPattern)
        t.expect(Rule(kind: .domainContains, pattern: "mail", browserID: "A").hasValidPattern)
    }

    t.run("savedRulesAreOwnerOnlyEvenAfterReplacingAnOlderFile") {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("settings.json")
        let store = SettingsStore(directory: dir)
        for iteration in 0...1 {
            if iteration == 1 {
                try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
            }
            t.expect(store.replace(Settings()))
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            t.expect(attributes[.posixPermissions] as? Int == 0o600)
        }
    }

    t.run("roundTripsSettings") {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = SettingsStore(directory: dir)
        var s = store.settings
        s.primaryBrowserID = "com.google.Chrome"
        s.rules = [Rule(kind: .domainContains, pattern: "meet.google.com", browserID: "com.google.Chrome")]
        s.cleanURLs = false
        store.replace(s)

        let reloaded = SettingsStore(directory: dir)
        t.expect(reloaded.settings == s, "reloaded settings differ")
    }

    t.run("corruptFileBacksUpAndReturnsDefaults") {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("{{{not json".utf8).write(to: dir.appendingPathComponent("settings.json"))

        let store = SettingsStore(directory: dir)
        t.expect(store.settings == Settings())
        let backup = dir.appendingPathComponent("settings.json.corrupt")
        t.expect(FileManager.default.fileExists(atPath: backup.path), "no .corrupt backup")
    }

    t.run("missingFileReturnsDefaults") {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        t.expect(SettingsStore(directory: dir).settings == Settings())
    }

    t.run("orderedBrowserIDsHonorsOrderThenAppendsRest") {
        var s = Settings()
        s.browserOrder = ["b", "gone", "a"]
        let ordered = s.orderedBrowserIDs(installed: ["a", "b", "c"])
        t.expect(ordered == ["b", "a", "c"], "got \(ordered)")
    }
}
