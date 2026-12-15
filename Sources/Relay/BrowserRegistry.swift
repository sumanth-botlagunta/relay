import AppKit
import RelayCore

@MainActor
final class BrowserRegistry: ObservableObject {
    nonisolated static let chromeBundleID = "com.google.Chrome"
    static let safariBundleID = "com.apple.Safari"

    @Published private var snapshot = BrowserSnapshot()
    var browsers: [Browser] { snapshot.browsers }
    var profileAccessDenied: Bool { snapshot.denied }
    var chromeProfiles: [ChromeProfile] {
        snapshot.denied ? ChromeProfileParser.fallbackProfiles(manualProfiles) : snapshot.profiles
    }
    var manualProfiles: [String: String] = [:]
    private let discovery = BrowserDiscovery()
    private var inFlight: Task<Void, Never>?

    static func isRecognizedBrowser(_ id: String) -> Bool {
        ["com.apple.Safari", "com.google.Chrome", "com.google.Chrome.canary",
         "org.mozilla.firefox", "org.mozilla.nightly", "com.brave.Browser", "com.microsoft.edgemac",
         "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "company.thebrowser.Browser",
         "company.thebrowser.dia", "com.kagi.kagimacOS", "app.zen-browser.zen"].contains(id)
    }

    // Concurrent startup, Settings and link requests share one scan. Awaiters
    // resume only after the complete snapshot has been published on MainActor.
    @discardableResult
    func refresh() -> Task<Void, Never> {
        if let inFlight { return inFlight }
        let task = Task {
            let result = await discovery.scan()
            if snapshot != result { snapshot = result }
            inFlight = nil
        }
        inFlight = task
        return task
    }

    nonisolated static func isRelayApplication(_ bundle: Bundle) -> Bool {
        BrowserIdentity.isRelay(bundleID: bundle.bundleIdentifier,
            executableName: bundle.object(forInfoDictionaryKey: "CFBundleExecutable") as? String,
            bundleName: bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
    }

    func browser(withID id: String?) -> Browser? {
        guard let id else { return nil }
        return browsers.first { $0.bundleID == id }
    }

    func icon(for browser: Browser) -> NSImage {
        NSWorkspace.shared.icon(forFile: browser.appURL.path)
    }
}

private struct BrowserSnapshot: Equatable, Sendable {
    var browsers: [Browser] = []
    var profiles: [ChromeProfile] = []
    var denied = false
}

private actor BrowserDiscovery {
    private var profileCache = ChromeProfileCache(localState: ChromeProfileParser.chromeRoot
        .appendingPathComponent("Local State"))
    private let ownBundleID = Bundle.main.bundleIdentifier ?? BrowserIdentity.relayBundleID

    func scan() -> BrowserSnapshot {
        let probe = URL(string: "https://example.com")!
        var seen = Set<String>()
        var found: [Browser] = []
        for appURL in NSWorkspace.shared.urlsForApplications(toOpen: probe) {
            guard let bundle = Bundle(url: appURL),
                  let bid = bundle.bundleIdentifier,
                  bid != ownBundleID,
                  !BrowserRegistry.isRelayApplication(bundle),
                  !seen.contains(bid)
            else { continue }
            seen.insert(bid)
            let info = bundle.infoDictionary
            let name = (info?["CFBundleDisplayName"] as? String)
                ?? (info?["CFBundleName"] as? String)
                ?? appURL.deletingPathExtension().lastPathComponent
            found.append(Browser(bundleID: bid, name: name, appURL: appURL))
        }
        guard seen.contains(BrowserRegistry.chromeBundleID) else { return BrowserSnapshot(browsers: found) }
        let profiles = profileCache.load()
        return BrowserSnapshot(browsers: found, profiles: profiles, denied: profileCache.accessDenied)
    }
}
