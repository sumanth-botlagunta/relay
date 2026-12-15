import AppKit
import RelayCore

struct PickerEntry: Identifiable {
    let id: String
    static let incognitoID = "chrome-incognito"
    static func profileID(_ directory: String) -> String { "chrome-profile-" + directory }
    let title: String
    let subtitle: String
    let badge: String?
    let icon: NSImage
    let target: BrowserLauncher.Target

    @MainActor
    static func build(model: AppModel) -> [PickerEntry] {
        let byID = Dictionary(uniqueKeysWithValues: model.registry.browsers.map { ($0.bundleID, $0) })
        let orderedIDs = model.settings.orderedBrowserIDs(installed: model.registry.browsers.map(\.bundleID))
        var entries = orderedIDs.compactMap { id -> PickerEntry? in
            guard !model.settings.hiddenBrowserIDs.contains(id), let browser = byID[id] else { return nil }
            return PickerEntry(id: id, title: browser.name,
                subtitle: BrowserRegistry.isRecognizedBrowser(id) ? "" : "Other web-link handler", badge: nil,
                icon: model.registry.icon(for: browser), target: .browser(id))
        }
        if model.settings.chromeExtras, let chrome = byID[BrowserRegistry.chromeBundleID],
           !model.settings.hiddenBrowserIDs.contains(chrome.bundleID) {
            let icon = model.registry.icon(for: chrome)
            entries.append(PickerEntry(id: incognitoID, title: "Chrome Incognito", subtitle: "Private window",
                badge: "eye.slash.fill", icon: icon, target: .chromeIncognito))
            // Even a single named profile is a useful explicit routing destination.
            for profile in model.registry.chromeProfiles {
                entries.append(PickerEntry(id: profileID(profile.directory), title: profile.name,
                    subtitle: "Chrome profile", badge: "person.crop.circle.fill", icon: icon,
                    target: .chromeProfile(profile.directory)))
            }
        }
        return model.settings.favoritesFirst(entries, id: \.id)
    }
}

@MainActor
final class PickerViewModel: ObservableObject {
    @Published var pendingCount = 0
    @Published var selection = 0
    @Published var useOriginal = false {
        didSet {
            if originalURL.host != cleanedURL.host { rememberDomain = false }
        }
    }
    @Published var showDetails = false
    @Published var rememberDomain = false
    private let allEntries: [PickerEntry]
    @Published var filter = "" {
        didSet {
            entries = filter.isEmpty ? allEntries : allEntries.filter {
                ($0.title + " " + $0.subtitle).localizedStandardContains(filter)
            }
            selection = 0
        }
    }

    func moveSelection(by step: Int) {
        guard !entries.isEmpty else { return }
        selection = (selection + entries.count + step) % entries.count
    }

    var hasDestinations: Bool { !allEntries.isEmpty }
    private(set) var entries: [PickerEntry]
    let cleanedURL: URL
    let originalURL: URL
    let warnings: [SecurityWarning]
    let context: String?
    let compact: Bool
    let pins: Set<String>
    let width: CGFloat
    let maxHeight: CGFloat

    init(entries: [PickerEntry], url: URL, originalURL: URL, warnings: [SecurityWarning], context: String?,
         compact: Bool = false, pins: Set<String> = []) {
        self.compact = compact
        self.pins = pins
        self.allEntries = entries
        self.entries = entries
        self.cleanedURL = url
        self.originalURL = originalURL
        self.warnings = warnings
        self.context = context
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let preferredWidth: CGFloat = compact ? max(390, 24 + CGFloat(min(entries.count, 6)) * 94) : 390
        width = min(preferredWidth, (screen?.visibleFrame.width ?? 1000) - 20)
        maxHeight = max(240, (screen?.visibleFrame.height ?? 800) - 24)
    }

    var url: URL { useOriginal ? originalURL : cleanedURL }
    var host: String { url.host ?? url.absoluteString }
    var warningHeight: CGFloat { warnings.count == 1 ? 40 : 70 }
    var height: CGFloat {
        let choicesHeight: CGFloat = entries.isEmpty ? 104 : (compact ? 94 : CGFloat(min(entries.count, 5)) * 52)
        return min(maxHeight, 164 + choicesHeight
            + (warnings.isEmpty ? 0 : warningHeight + 20) + (showDetails ? (cleanedURL == originalURL ? 76 : 108) : 0) + (context == nil ? 0 : 26)
            + (pendingCount > 0 ? 22 : 0))
    }
}

enum PickerChoice {
    case open(PickerEntry)
    case copy
    case skip
    case settings
    case cancel
    case deactivate
}
