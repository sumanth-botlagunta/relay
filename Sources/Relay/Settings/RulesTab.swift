import AppKit
import SwiftUI
import RelayCore

extension Rule.Kind {
    var label: String {
        switch self {
        case .domainExact: return "Exact domain"
        case .domainAndSubdomains: return "Domain + subdomains"
        case .domainContains: return "Contains (advanced)"
        case .sourceApp: return "Link from app"
        }
    }
}

struct RulesTab: View {
    @ObservedObject var model: AppModel
    @State private var testURL = ""
    @State private var testSource = ""

    @State private var editing: Rule?
    @State private var deleting: Rule?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Routing rules").font(.title3.bold())
                Spacer()
                Button("Add Rule", systemImage: "plus") {
                    editing = Rule(kind: .domainExact, pattern: "",
                                   browserID: model.primaryBrowser?.bundleID ?? BrowserRegistry.safariBundleID)
                }.buttonStyle(.borderedProminent)
            }
            Text("First match wins. Use the arrows to change priority. Links with warnings still ask first.")
                .font(.callout).foregroundStyle(.secondary)
            if model.settings.rules.isEmpty {
                ContentUnavailableView("Choose where links open", systemImage: "arrow.triangle.branch",
                    description: Text("Add a rule for a website or app, or remember a choice in the picker."))
            } else {
                List {
                    ForEach(Array(model.settings.rules.enumerated()), id: \.element.id) { index, rule in
                        RuleSummary(rule: rule, priority: index + 1, model: model,
                                    edit: { editing = rule }, delete: { deleting = rule })
                    }.onMove { model.settings.rules.move(fromOffsets: $0, toOffset: $1) }
                }.listStyle(.inset)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
            }
            VStack(alignment: .leading, spacing: 10) {
                Label("Test a link", systemImage: "arrow.triangle.branch").font(.headline)
                HStack {
                    TextField("https://example.com/page", text: $testURL).textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Link to test")
                    SourceAppPicker(selection: $testSource, placeholder: "Any source app").frame(width: 210)
                }
                Text(preview).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }.padding(14).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(18)
        .sheet(item: $editing) { draft in
            RuleEditor(model: model, rule: draft)
        }
        .alert("Delete this rule?", isPresented: Binding(get: { deleting != nil },
            set: { if !$0 { deleting = nil } }), presenting: deleting) { rule in
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { model.settings.rules.removeAll { $0.id == rule.id } }
            } message: { rule in
                Text("Remove the rule for “\(rule.pattern)”? Other rules will keep their order.")
            }
    }

    private var preview: String {
        guard !testURL.isEmpty else { return "Preview the result without opening a browser." }
        guard let original = URLExtractor.extractWebURL(from: testURL) else { return "Enter a complete web link with a valid website name." }
        let url = model.settings.cleanURLs ? URLCleaner.clean(original) : original
        let warnings = LinkHandler.warnings(original: original, cleaned: url, enabled: model.settings.securityWarnings)
        if !warnings.isEmpty { return "Relay will ask first: this link has a warning." }
        let result = LinkRouter.route(host: url.host, sourceAppID: testSource, settings: model.settings,
            temporaryDefaultID: model.activeTempBrowserID, isPaused: model.isPaused, installed: model.installedIDs)
        let reason: String
        if model.isPaused { reason = "Paused · " }
        else if model.activeTempBrowserID != nil { reason = "Temporary default · " }
        else if let match = LinkRouter.matchingRule(host: url.host, sourceAppID: testSource,
                        settings: model.settings, installed: model.installedIDs),
                let index = model.settings.rules.firstIndex(where: { $0.id == match.id }) {
            reason = "Rule \(index + 1) · "
        } else { reason = "" }
        switch result {
        case .showPicker: return "No matching rule. Relay will show the browser picker."
        case .open(let id): return reason + "Opens in " + (model.registry.browser(withID: id)?.name ?? id) + "."
        case .openChromeIncognito: return reason + "Opens in Chrome Incognito."
        case .openChromeProfile(let directory):
            guard let profile = model.registry.chromeProfiles.first(where: { $0.directory == directory }) else {
                return reason + "Saved profile unavailable. Relay will show the browser picker."
            }
            return reason + "Opens in Chrome profile “\(profile.name)”."
        }
    }
}

private struct RuleSummary: View {
    let rule: Rule
    let priority: Int
    @ObservedObject var model: AppModel
    let edit: () -> Void
    let delete: () -> Void

    private func move(by offset: Int) {
        guard let index = model.settings.rules.firstIndex(where: { $0.id == rule.id }),
              model.settings.rules.indices.contains(index + offset) else { return }
        model.settings.rules.swapAt(index, index + offset)
    }

    private var pattern: String {
        guard rule.hasValidPattern else { return "Incomplete rule" }
        if rule.kind == .sourceApp, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.pattern) {
            return url.deletingPathExtension().lastPathComponent
        }
        return rule.pattern
    }

    private var target: String {
        guard let browser = model.registry.browser(withID: rule.browserID) else { return "Browser unavailable" }
        if browser.bundleID == BrowserRegistry.chromeBundleID {
            if rule.incognito == true { return "Incognito" }
            if let directory = rule.profileDirectory {
                return model.registry.chromeProfiles.first { $0.directory == directory }?.name ?? "Profile unavailable"
            }
        }
        return browser.name
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(priority)").accessibilityLabel("Priority \(priority)")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 24, height: 24).background(.quaternary, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(pattern).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                Text(rule.kind.label).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).help(rule.pattern)
            Image(systemName: "arrow.right").foregroundStyle(.secondary).accessibilityHidden(true)
            HStack(spacing: 7) {
                if let browser = model.registry.browser(withID: rule.browserID) {
                    Image(nsImage: model.registry.icon(for: browser)).resizable().frame(width: 23, height: 23)
                }
                Text(target).lineLimit(1).help(target)
            }.frame(width: 162, alignment: .leading)
            Button("Move up", systemImage: "chevron.up") {
                move(by: -1)
            }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(priority == 1).help("Move up")
            Button("Move down", systemImage: "chevron.down") {
                move(by: 1)
            }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(priority == model.settings.rules.count).help("Move down")
            Button("Edit", action: edit).buttonStyle(.bordered).controlSize(.small)
            Button("Delete rule", systemImage: "trash", role: .destructive, action: delete)
                .labelStyle(.iconOnly).buttonStyle(.borderless).help("Delete rule")
        }
        .padding(.vertical, 6)
        .contextMenu {
            Button("Edit Rule…", action: edit)
            Button("Delete Rule…", role: .destructive, action: delete)
        }
    }
}

struct SourceAppPicker: View {
    @Binding var selection: String
    var placeholder = "Choose app…"
    private var runningApps: [NSRunningApplication] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier.map { seen.insert($0).inserted } == true
        }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }
    var body: some View {
        HStack(spacing: 5) {
            Picker("Source app", selection: $selection) {
                Text(placeholder).tag("")
                if !selection.isEmpty, !runningApps.contains(where: { $0.bundleIdentifier == selection }) {
                    Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier: selection)?.deletingPathExtension().lastPathComponent ?? selection).tag(selection)
                }
                ForEach(runningApps, id: \.processIdentifier) { Text($0.localizedName ?? $0.bundleIdentifier ?? "App").tag($0.bundleIdentifier ?? "") }
            }.labelsHidden()
            Button { browse() } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless).help("Choose an installed app, including one that is not running")
                .accessibilityLabel("Choose installed source app")
        }
    }
    private func browse() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Choose App"
        if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier { selection = id }
    }
}
