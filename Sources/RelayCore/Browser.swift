import Foundation

public struct Browser: Identifiable, Hashable, Codable, Sendable {
    public let bundleID: String
    public let name: String
    public let appURL: URL

    public var id: String { bundleID }

    public init(bundleID: String, name: String, appURL: URL) {
        self.bundleID = bundleID
        self.name = name
        self.appURL = appURL
    }
}

public struct ChromeProfile: Equatable, Sendable {
    public let directory: String
    public let name: String

    public init(directory: String, name: String) {
        self.directory = directory
        self.name = name
    }
}

public enum ChromeProfileParser {
    public static var chromeRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Google/Chrome", isDirectory: true)
    }

    // Only the default Chrome data root can be addressed by --profile-directory.
    // Accept a pasted Profile Path or its final folder name, never a custom root.
    public static func manualDirectory(_ input: String) -> String? {
        let path = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = chromeRoot.path + "/"
        let folder = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
        if folder == "Default" { return folder }
        guard folder.hasPrefix("Profile "), let number = Int(folder.dropFirst(8)),
              number > 0, folder == "Profile \(number)" else { return nil }
        return folder
    }

    public static func fallbackProfiles(_ labels: [String: String]) -> [ChromeProfile] {
        labels.compactMap { directory, name -> ChromeProfile? in
            let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard manualDirectory(directory) == directory, !label.isEmpty,
                  label.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
            return ChromeProfile(directory: directory, name: label)
        }.sorted { ($0.name, $0.directory) < ($1.name, $1.directory) }
    }

    public static func parse(localStateJSON data: Data) -> [ChromeProfile] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let profile = root["profile"] as? [String: Any],
              let cache = profile["info_cache"] as? [String: Any]
        else { return [] }
        return cache.compactMap { key, value -> ChromeProfile? in
            // Chrome expects one profile directory name relative to its data root.
            guard !key.isEmpty, key != ".", key != "..",
                  key.rangeOfCharacter(from: .controlCharacters) == nil,
                  !key.contains("/"), !key.contains("\\"),
                  let info = value as? [String: Any],
                  let name = info["name"] as? String else { return nil }
            return ChromeProfile(directory: key, name: name)
        }
        .sorted { $0.name < $1.name }
    }
}
