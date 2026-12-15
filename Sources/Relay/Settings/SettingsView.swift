import AppKit
import ServiceManagement
import SwiftUI
import RelayCore

struct SettingsView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            if let error = model.persistenceError {
                VStack(alignment: .leading, spacing: 6) {
                    Label(error, systemImage: "exclamationmark.triangle").font(.callout)
                    HStack {
                        if !model.preferencesReadOnly { Button("Retry Save") { model.retrySave() } }
                        if let backup = model.recoveryURL {
                            Button("Show Recovery File") { NSWorkspace.shared.activateFileViewerSelecting([backup]) }
                        }
                    }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.orange.opacity(0.15))
            }
            TabView {
                GeneralTab(model: model).tabItem { Label("General", systemImage: "gearshape") }
                RulesTab(model: model).tabItem { Label("Rules", systemImage: "arrow.triangle.branch") }
                BrowsersTab(model: model).tabItem { Label("Browsers", systemImage: "network") }
                DiagnosticsTab(model: model).tabItem { Label("Setup & Help", systemImage: "questionmark.circle") }
            }.disabled(model.preferencesReadOnly)
        }.frame(minWidth: 640, minHeight: 520)
    }
}

struct GeneralTab: View {
    @ObservedObject var model: AppModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var isDefaultBrowser = DefaultBrowser.isDefault

    var body: some View {
        Form {
            Section {
                if isDefaultBrowser {
                    Label("Relay is your default browser", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    LabeledContent("Make Relay your default to catch clicked links") {
                        Button("Make Default…") { DefaultBrowser.request { isDefaultBrowser = DefaultBrowser.isDefault } }
                    }
                }
            }
            Picker("Primary browser", selection: $model.settings.primaryBrowserID) {
                Text("Automatic (Safari)").tag(String?.none)
                if let id = model.settings.primaryBrowserID, !model.installedIDs.contains(id) {
                    Text("Not installed (\(id))").tag(Optional(id))
                }
                ForEach(model.registry.browsers) { Text($0.name).tag(Optional($0.bundleID)) }
            }
            Text("Used while paused or when a temporary browser is unavailable. Other links show the picker unless a rule matches.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enable in
                    do {
                        if enable { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        if SMAppService.mainApp.status == .requiresApproval {
                            AppFeedback.message("Allow Relay at login", detail: "Approve Relay in System Settings → General → Login Items & Extensions.")
                        }
                    } catch {
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                        AppFeedback.message("Login setting could not be changed", detail: error.localizedDescription)
                    }
                }
            Section("Links") {
                Toggle("Remove tracking junk from links", isOn: $model.settings.cleanURLs)
                Toggle("Warn about suspicious links, including automatic routes", isOn: $model.settings.securityWarnings)
            }
            Section("Shortcuts") {
                Picker("Hold while clicking to always show the picker", selection: $model.settings.pickerModifier) {
                    ForEach(PickerModifier.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Send current tab / clipboard link", selection: $model.settings.sendTabShortcut) {
                    ForEach(SendTabShortcut.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                if let error = model.shortcutError { Label(error, systemImage: "exclamationmark.triangle").font(.caption) }
            }
        }.formStyle(.grouped)
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
    }
    private func refresh() {
        isDefaultBrowser = DefaultBrowser.isDefault
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private struct TestPickerButton: View {
    var body: some View {
        Button("Test Picker", systemImage: "arrow.triangle.branch") {
            LinkHandler.handle(rawURL: URL(string: "https://example.com/?utm_source=relay-test")!,
                sourceAppID: nil, forcePicker: true, context: "Test link · Choose a browser to open example.com.")
        }
    }
}

struct BrowsersTab: View {
    @State private var managingProfiles = false
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Picker layout", selection: $model.settings.compactPicker) {
                    Label("List", systemImage: "list.bullet").tag(false)
                    Label("Compact", systemImage: "rectangle.split.3x1").tag(true)
                }.pickerStyle(.segmented).frame(maxWidth: 310)
                Spacer()
                TestPickerButton()
                Button("Refresh", systemImage: "arrow.clockwise") { model.registry.refresh() }
                    .help("Refresh browsers and Chrome profiles")
            }
            Text("Drag to set browser order. Pinned choices appear first in the picker. Uncheck to hide.")
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(orderedBrowsers) { browser in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true)
                        Image(nsImage: model.registry.icon(for: browser)).resizable().frame(width: 24, height: 24)
                        VStack(alignment: .leading) {
                            Text(browser.name).fontWeight(.medium)
                            if browser.bundleID == model.primaryBrowser?.bundleID {
                                Text("Primary browser").font(.caption).foregroundStyle(.secondary)
                            }
                            if !BrowserRegistry.isRecognizedBrowser(browser.bundleID) {
                                Text("Other web-link handler").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        pinButton(id: browser.bundleID, name: browser.name)
                        Toggle("Show \(browser.name)", isOn: visibleBinding(browser)).labelsHidden()
                    }.padding(.vertical, 4)
                }
                .onMove { from, to in
                    var ids = orderedBrowsers.map(\.bundleID)
                    ids.move(fromOffsets: from, toOffset: to)
                    model.settings.browserOrder = ids
                }
            }
            .listStyle(.inset).frame(minHeight: 104, maxHeight: 210)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.separator, lineWidth: 0.5))
            if !orderedBrowsers.isEmpty && orderedBrowsers.allSatisfy({ model.settings.hiddenBrowserIDs.contains($0.bundleID) }) {
                Label("All entries are hidden. The picker will let you copy the link or open Settings.", systemImage: "info.circle")
                    .font(.callout)
            }
            HStack {
                Text("Chrome profiles").font(.headline)
                Spacer()
                if model.registry.profileAccessDenied || !model.settings.manualChromeProfiles.isEmpty {
                    Button("Manage Profiles…") { managingProfiles = true }
                }
            }
            HStack {
                Toggle("Show Incognito and named profiles in the picker", isOn: $model.settings.chromeExtras)
                Spacer()
                if model.registry.browser(withID: BrowserRegistry.chromeBundleID) != nil {
                    Text("Incognito").font(.caption).foregroundStyle(.secondary)
                    pinButton(id: PickerEntry.incognitoID, name: "Incognito")
                }
            }
            if model.settings.hiddenBrowserIDs.contains(BrowserRegistry.chromeBundleID) {
                Label("Show Google Chrome above to see its profiles in the picker.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            } else if model.registry.profileAccessDenied {
                Label(model.registry.chromeProfiles.isEmpty
                      ? "Automatic discovery is blocked. Use Manage Profiles to add a profile."
                      : "Using manually added profiles because automatic discovery is blocked.",
                      systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            } else if !model.settings.manualChromeProfiles.isEmpty {
                Text("Automatically discovered profiles take priority over manual entries.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !model.registry.chromeProfiles.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(model.registry.chromeProfiles, id: \.directory) { profile in
                            HStack(spacing: 8) {
                                Label(profile.name, systemImage: "person.crop.circle").lineLimit(1)
                                Spacer()
                                Text(profile.directory).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                pinButton(id: PickerEntry.profileID(profile.directory), name: profile.name)
                            }
                        }
                    }.padding(10)
                }
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
            } else if !model.registry.profileAccessDenied {
                Text("No named profiles found. Open Chrome, then refresh.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .sheet(isPresented: $managingProfiles) { ManualProfilesView(model: model) }
    }
    private func pinButton(id: String, name: String) -> some View {
        let pinned = model.settings.pinnedIDs.contains(id)
        let label = (pinned ? "Unpin " : "Pin ") + name
        return Button { model.settings.togglePin(id) } label: {
            Image(systemName: pinned ? "pin.fill" : "pin")
                .foregroundStyle(pinned ? Color.accentColor : Color.secondary)
                .frame(width: 22, height: 22).contentShape(Rectangle())
        }.buttonStyle(.borderless).help(label).accessibilityLabel(label)
    }

    private var orderedBrowsers: [Browser] {
        let byID = Dictionary(uniqueKeysWithValues: model.registry.browsers.map { ($0.bundleID, $0) })
        return model.settings.orderedBrowserIDs(installed: model.registry.browsers.map(\.bundleID)).compactMap { byID[$0] }
    }
    private func visibleBinding(_ browser: Browser) -> Binding<Bool> {
        Binding(get: { !model.settings.hiddenBrowserIDs.contains(browser.bundleID) }, set: {
            if $0 { model.settings.hiddenBrowserIDs.remove(browser.bundleID) }
            else { model.settings.hiddenBrowserIDs.insert(browser.bundleID) }
        })
    }
}

private struct DiagnosticsTab: View {
    @ObservedObject var model: AppModel
    @State private var refreshID = UUID()
    var body: some View {
        Form {
            Section("Installation") {
                LabeledContent("Version", value: RelayVersion.current)
                LabeledContent("Location") { Text(Bundle.main.bundleURL.path).textSelection(.enabled) }
                ForEach(["http", "https"], id: \.self) { scheme in
                    LabeledContent(scheme.uppercased()) {
                        Label(DefaultBrowser.handler(for: scheme)?.deletingPathExtension().lastPathComponent ?? "No handler",
                              systemImage: DefaultBrowser.isDefault(for: scheme) ? "checkmark.circle" : "exclamationmark.circle")
                    }
                }
                HStack {
                    Button("Refresh Status") { refreshID = UUID(); model.registry.refresh() }
                    TestPickerButton()
                }
            }.id(refreshID)
            Section("Send a tab") {
                Text("Use \(model.settings.sendTabShortcut.label) or the Relay menu. The first request to read a browser tab may ask for Automation permission. If denied, allow Relay in System Settings → Privacy & Security → Automation.")
                Text("If a tab cannot be read, the picker clearly identifies any clipboard link used instead.")
            }
            Section("Picker tips") {
                Text("Type a browser or profile name to filter. Use the arrow keys to select and Return to open. With no filter, 1–9 open the numbered destinations.")
                Text("Escape clears a filter first, then dismisses all links. Skip moves to the next link. Command-C copies the selected address.")
                Text("“Remember this choice” saves an exact-domain rule after a successful launch. Links with warnings still ask first.")
                Text("Hold the modifier selected in General while clicking to override a rule, pause, or temporary default. Some source apps reserve modified clicks for their own actions.")
            }
        }.formStyle(.grouped)
    }
}
