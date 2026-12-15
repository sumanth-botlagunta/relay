import SwiftUI
import RelayCore

struct RuleEditor: View {
    @ObservedObject var model: AppModel
    @State var rule: Rule
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editingPattern: Bool

    private var existing: Bool { model.settings.rules.contains { $0.id == rule.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(existing ? "Edit rule" : "New rule").font(.title2.bold())
            VStack(alignment: .leading, spacing: 10) {
                Label("When a link matches", systemImage: "link").font(.headline)
                Picker("Match type", selection: $rule.kind) {
                    ForEach(Rule.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
                }.labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: rule.kind) { old, new in
                        if (old == .sourceApp) != (new == .sourceApp) { rule.pattern = "" }
                    }
                if rule.kind == .sourceApp {
                    SourceAppPicker(selection: $rule.pattern)
                } else {
                    TextField(rule.kind == .domainContains ? "Text in the domain" : "example.com", text: $rule.pattern)
                        .textFieldStyle(.roundedBorder).accessibilityLabel("Domain pattern").focused($editingPattern)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Label("Open in", systemImage: "arrow.up.forward.app").font(.headline)
                Picker("Browser", selection: $rule.browserID) {
                    if !model.installedIDs.contains(rule.browserID) {
                        Text("Not installed (\(rule.browserID))").tag(rule.browserID)
                    }
                    ForEach(model.registry.browsers) { Text($0.name).tag($0.bundleID) }
                }.labelsHidden()
                    .onChange(of: rule.browserID) { _, _ in rule.profileDirectory = nil; rule.incognito = nil }
                if rule.browserID == BrowserRegistry.chromeBundleID {
                    Picker("Chrome destination", selection: destination) {
                        Text("Default profile").tag("default")
                        Text("Incognito").tag("private")
                        if let directory = rule.profileDirectory,
                           !model.registry.chromeProfiles.contains(where: { $0.directory == directory }) {
                            Text("Unavailable profile: \(directory)").tag("profile:" + directory)
                        }
                        ForEach(model.registry.chromeProfiles, id: \.directory) {
                            Text($0.name).tag("profile:" + $0.directory)
                        }
                    }
                }
            }
            Label(note ?? scopeHint, systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 34, alignment: .topLeading)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(existing ? "Save Changes" : "Add Rule") {
                    rule.pattern = rule.pattern.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let index = model.settings.rules.firstIndex(where: { $0.id == rule.id }) {
                        model.settings.rules[index] = rule
                    } else {
                        model.settings.rules.append(rule)
                    }
                    dismiss()
                }.keyboardShortcut(.defaultAction)
                    .disabled(!rule.hasValidPattern || !model.installedIDs.contains(rule.browserID))
            }
        }.padding(22).frame(width: 440)
            .onAppear { editingPattern = rule.kind != .sourceApp }
    }

    private var scopeHint: String {
        switch rule.kind {
        case .domainExact: return "Only this domain matches. Subdomains use their own rules."
        case .domainAndSubdomains: return "This domain and all its subdomains match."
        case .sourceApp: return "Applies when Relay can identify this app as the sender."
        case .domainContains: return "Matches text anywhere in the domain, including unrelated sites."
        }
    }

    private var destination: Binding<String> {
        Binding(get: {
            if rule.incognito == true { return "private" }
            return rule.profileDirectory.map { "profile:" + $0 } ?? "default"
        }, set: { value in
            rule.incognito = value == "private" ? true : nil
            rule.profileDirectory = value.hasPrefix("profile:") ? String(value.dropFirst(8)) : nil
        })
    }

    private var note: String? {
        if rule.pattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Choose an app or enter a domain to activate this rule." }
        if rule.kind == .domainExact || rule.kind == .domainAndSubdomains,
           LinkRouter.normalizedDomain(rule.pattern) == nil { return "Use a domain only, without a scheme, path, port, or wildcard." }
        if !model.registry.browsers.contains(where: { $0.bundleID == rule.browserID }) { return "This rule is skipped until its browser is installed." }
        let index = model.settings.rules.firstIndex(where: { $0.id == rule.id }) ?? model.settings.rules.count
        if model.settings.rules.prefix(index).contains(where: {
               model.installedIDs.contains($0.browserID) &&
               LinkRouter.matches($0, host: rule.kind == .sourceApp ? nil : rule.pattern,
                                  sourceAppID: rule.kind == .sourceApp ? rule.pattern : nil)
           }) { return "An earlier rule also matches this example. Check the order with Test a link." }

        return nil
    }
}
