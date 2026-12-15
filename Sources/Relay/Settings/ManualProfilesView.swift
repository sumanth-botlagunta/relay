import SwiftUI
import RelayCore

struct ManualProfilesView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var path = ""
    @State private var name = ""

    @FocusState private var editingName: Bool

    private var directory: String? { ChromeProfileParser.manualDirectory(path) }
    private var label: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSave: Bool {
        directory != nil && !label.isEmpty && label.rangeOfCharacter(from: .controlCharacters) == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Manual Chrome profiles").font(.title2.bold())
            Text("In the Chrome profile you want to use, open chrome://version and paste the Profile Path below. Relay saves only the folder name and your label.")
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            TextField("Profile Path or folder name", text: $path)
            TextField("Label, such as Work", text: $name).focused($editingName)
            HStack {
                Text(directory ?? "Use Default or Profile followed by a number, such as Profile 1.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(directory.flatMap { model.settings.manualChromeProfiles[$0] } == nil ? "Add" : "Update") {
                    guard let directory else { return }
                    model.settings.manualChromeProfiles[directory] = label
                    path = ""
                    name = ""
                }
                .disabled(!canSave)
                .keyboardShortcut(.defaultAction)
            }
            List {
                ForEach(model.settings.manualChromeProfiles.keys.sorted(), id: \.self) { key in
                    HStack {
                        Text(model.settings.manualChromeProfiles[key] ?? "").lineLimit(1)
                        Spacer()
                        Text(key).foregroundStyle(.secondary)
                        Button("Edit") {
                            path = key
                            name = model.settings.manualChromeProfiles[key] ?? ""
                            editingName = true
                        }.buttonStyle(.borderless)
                        Button("Remove") {
                            if directory == key { path = ""; name = "" }
                            model.settings.manualChromeProfiles.removeValue(forKey: key)
                        }.buttonStyle(.borderless)
                    }
                }
            }.frame(height: 104)
                .overlay {
                    if model.settings.manualChromeProfiles.isEmpty {
                        Text("Your saved profiles will appear here.").foregroundStyle(.secondary)
                    }
                }
            Text("Relay uses these entries only when access is denied. Verify the folder before saving. Chrome may create a new profile if the folder no longer exists.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
        }.textFieldStyle(.roundedBorder).padding(20).frame(width: 480)
    }
}
