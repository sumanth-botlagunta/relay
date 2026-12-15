import Foundation
import RelayCore

private let sampleLocalState = """
{
  "profile": {
    "info_cache": {
      "Default": { "name": "Personal" },
      "Profile 1": { "name": "Work" },
      "Profile 2": { "gaia_id": "x" }
    }
  }
}
""".data(using: .utf8)!

func chromeProfileParserTests() {
    t.run("manualProfilesUseOnlyStandardChromeFolders") {
        let root = ChromeProfileParser.chromeRoot.path
        t.expect(ChromeProfileParser.manualDirectory(root + "/Profile 3") == "Profile 3")
        t.expect(ChromeProfileParser.manualDirectory(" Default ") == "Default")
        for path in ["", "/other/Default", "../Default", "Profile -1", "Profile 0", "Profile 01",
                     "Profile 2/sub", root + "/../Default", "--incognito", "Guest Profile"] {
            t.expect(ChromeProfileParser.manualDirectory(path) == nil, path)
        }
        var settings = Settings()
        settings.manualChromeProfiles = ["Default": "Personal", "Profile 3": " Office ", "../fake": "Bad", "Profile 4": " "]
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        t.expect(ChromeProfileParser.fallbackProfiles(restored.manualChromeProfiles) == [
            ChromeProfile(directory: "Profile 3", name: "Office"),
            ChromeProfile(directory: "Default", name: "Personal")
        ])
        let legacy = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        t.expect(legacy.manualChromeProfiles.isEmpty)
    }

    t.run("distinguishesPermissionDenialFromMissingState") {
        for code in [EPERM, EACCES] {
            let error = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
            t.expect(ChromeProfileCache.isPermissionError(error))
            t.expect(ChromeProfileCache.isPermissionError(NSError(domain: NSCocoaErrorDomain, code: 513,
                userInfo: [NSUnderlyingErrorKey: error])))
        }
        t.expect(!ChromeProfileCache.isPermissionError(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError)))
        var cache = ChromeProfileCache(localState: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        t.expect(cache.load().isEmpty && !cache.accessDenied)
    }

    t.run("acceptsOnlySingleProfileDirectoryNames") {
        let keys = ["", ".", "..", "../other", "/absolute", "nested/name", "a\\b", "bad\u{0}name", "Profile 1"]
        let entries = Dictionary(uniqueKeysWithValues: keys.map { ($0, ["name": "Example"]) })
        let data = try JSONSerialization.data(withJSONObject: ["profile": ["info_cache": entries]])
        t.expect(ChromeProfileParser.parse(localStateJSON: data).map(\.directory) == ["Profile 1"])
    }

    t.run("profilesFollowLocalStateChangesAndDeletion") {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var cache = ChromeProfileCache(localState: url)
        t.expect(cache.load().isEmpty)
        try sampleLocalState.write(to: url)
        t.expect(cache.load().map(\.name) == ["Personal", "Work"])
        t.expect(cache.load().map(\.name) == ["Personal", "Work"])

        let updated = String(decoding: sampleLocalState, as: UTF8.self)
            .replacingOccurrences(of: "Work", with: "Team")
        try Data(updated.utf8).write(to: url, options: .atomic)
        t.expect(cache.load().map(\.name) == ["Personal", "Team"])
        try Data("invalid".utf8).write(to: url)
        t.expect(cache.load().isEmpty)
        try sampleLocalState.write(to: url)
        t.expect(cache.load().count == 2)
        try FileManager.default.removeItem(at: url)
        t.expect(cache.load().isEmpty)
    }

    t.run("parsesProfilesSortedByName") {
        let profiles = ChromeProfileParser.parse(localStateJSON: sampleLocalState)
        t.expect(profiles == [
            ChromeProfile(directory: "Default", name: "Personal"),
            ChromeProfile(directory: "Profile 1", name: "Work"),
        ], "got \(profiles)")
    }

    t.run("garbageDataYieldsEmpty") {
        t.expect(ChromeProfileParser.parse(localStateJSON: Data("not json".utf8)) == [])
        t.expect(ChromeProfileParser.parse(localStateJSON: Data("{}".utf8)) == [])
    }
}
