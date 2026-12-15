import SwiftUI
import RelayCore

struct PickerView: View {
    @ObservedObject var vm: PickerViewModel
    let choose: (PickerChoice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.title3.weight(.medium)).foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open link").font(.caption).foregroundStyle(.secondary)
                    Text(vm.host).font(.headline).lineLimit(1).truncationMode(.middle).help(vm.host)
                }
                Spacer(minLength: 0)
                if vm.pendingCount > 0 {
                    Text("+\(vm.pendingCount)").font(.caption.monospacedDigit().weight(.medium))
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.quaternary, in: Capsule())
                        .accessibilityLabel(vm.pendingCount == 1 ? "1 more link waiting" : "\(vm.pendingCount) more links waiting")
                }
                Button { choose(.cancel) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                        .frame(width: 24, height: 24).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .help(vm.pendingCount > 0 ? "Dismiss all links" : "Cancel")
                    .accessibilityLabel(vm.pendingCount > 0 ? "Dismiss All Links" : "Cancel")
            }
            if let context = vm.context {
                Text(context).font(.caption).foregroundStyle(.secondary).lineLimit(2).help(context)
            }
            if vm.pendingCount > 0 {
                Text("Links open in the background while you choose.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !vm.warnings.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(vm.warnings, id: \.message) { warning in
                            Label(warning.message, systemImage: "exclamationmark.triangle.fill")
                                .font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: vm.warningHeight).padding(8)
                .foregroundStyle(.primary)
                .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Check this link before opening")
            }
            HStack {
                Button {
                    vm.showDetails.toggle()
                } label: {
                    Label(vm.showDetails ? "Hide link details" : "Show full link", systemImage: vm.showDetails ? "chevron.up" : "chevron.down")
                }.buttonStyle(.plain)
                Spacer()
                if vm.compact && CGFloat(vm.entries.count) * 94 > vm.width - 24 {
                    Button("Previous", systemImage: "chevron.left") { vm.moveSelection(by: -1) }
                        .labelStyle(.iconOnly).help("Previous destination (←)")
                    Text("\(vm.selection + 1) of \(vm.entries.count)").monospacedDigit()
                    Button("Next", systemImage: "chevron.right") { vm.moveSelection(by: 1) }
                        .labelStyle(.iconOnly).help("Next destination (→)")
                }
                if vm.originalURL != vm.cleanedURL && !vm.showDetails {
                    Label(vm.useOriginal ? "Original link" : "Cleaned link",
                          systemImage: vm.useOriginal ? "link" : "sparkles")
                        .foregroundStyle(.secondary)
                }
            }.font(.caption)
            if vm.showDetails {
                VStack(alignment: .leading, spacing: 6) {
                    if vm.originalURL != vm.cleanedURL {
                        Picker("Link to open", selection: $vm.useOriginal) {
                            Text("Cleaned").tag(false)
                            Text("Original").tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    ScrollView {
                        Text(vm.url.absoluteString).font(.caption.monospaced()).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 50)
                }
                .padding(8).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
            Divider()
            if !vm.hasDestinations {
                VStack(spacing: 8) {
                    Text("No visible browsers").font(.headline)
                    Text("Enable a browser in Settings, then try the link again. You can also copy it below.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Open Settings") { choose(.settings) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if vm.entries.isEmpty {
                VStack(spacing: 8) {
                    Label("No matching browser or profile", systemImage: "magnifyingglass")
                    Text("Press Esc to clear the filter.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(vm.compact ? .horizontal : .vertical) {
                        let layout = vm.compact ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 3))
                        layout {
                            ForEach(Array(vm.entries.enumerated()), id: \.element.id) { index, entry in
                                EntryButton(entry: entry, index: index, vm: vm, choose: choose)
                                    .id(index)
                            }
                        }
                    }
                    .scrollIndicators(vm.compact ? .hidden : .automatic, axes: .horizontal)
                    .onChange(of: vm.filter) { _, _ in proxy.scrollTo(0, anchor: vm.compact ? .leading : .top) }
                    .onChange(of: vm.selection) { _, index in proxy.scrollTo(index) }
                }.frame(maxHeight: .infinity)
            }
            Divider()
            if vm.hasDestinations {
                Toggle("Remember this choice for this exact domain", isOn: $vm.rememberDomain)
                    .font(.caption)
                    .disabled(vm.entries.isEmpty || LinkRouter.normalizedDomain(vm.host) == nil)
                    .help("Adds a rule for \(vm.host). Suspicious links will still ask first.")
            }
            HStack(spacing: 12) {
                if !vm.filter.isEmpty {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    Text(vm.filter).lineLimit(1).truncationMode(.head).accessibilityLabel("Filtering by \(vm.filter)")
                    Button("Clear", systemImage: "xmark.circle.fill") { vm.filter = "" }
                        .labelStyle(.iconOnly).help("Clear filter (Esc)").buttonStyle(.plain)
                } else if vm.hasDestinations {
                    Label("Type to filter", systemImage: "magnifyingglass")
                        .foregroundStyle(.secondary).help("Type a browser or profile name. Use ↑↓ and Return to open.")
                }
                Spacer(minLength: 0)
                if vm.pendingCount > 0 {
                    Button("Skip") { choose(.skip) }.buttonStyle(.bordered)
                        .help("Skip this link and continue to the next")
                }
                Button { choose(.copy) } label: {
                    Label("Copy Link", systemImage: "doc.on.doc")
                }.buttonStyle(.bordered).fixedSize().help("Copy the selected address (⌘C)")
            }.font(.callout).controlSize(.small)
        }
        .padding(14)
        .frame(width: vm.width, height: vm.height)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.68), in: RoundedRectangle(cornerRadius: 16))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator, lineWidth: 0.5))
    }
}

private struct EntryRow: View {
    let entry: PickerEntry
    let index: Int
    let selected: Bool
    let hovered: Bool
    let filtering: Bool
    let pinned: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: entry.icon).resizable().frame(width: 30, height: 30)
                .overlay(alignment: .bottomTrailing) {
                    if let badge = entry.badge {
                        Image(systemName: badge).font(.system(size: 12, weight: .bold))
                            .padding(2).background(.background, in: Circle()).offset(x: 5, y: 3)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                if !entry.subtitle.isEmpty { Text(entry.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 6)
            if pinned { Image(systemName: "pin.fill").foregroundStyle(Color.accentColor).font(.caption) }
            if selected {
                Image(systemName: "return").foregroundStyle(Color.accentColor)
            }
            if !filtering && index < 9 {
                Text("\(index + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: 21, height: 23).background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
            }
        }
        .padding(.horizontal, 10).frame(height: 49).frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Color.accentColor.opacity(0.18) : hovered ? Color.primary.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
    }
}

private struct EntryButton: View {
    let entry: PickerEntry
    let index: Int
    @ObservedObject var vm: PickerViewModel
    @State private var hovered = false
    let choose: (PickerChoice) -> Void
    private var pinned: Bool { vm.pins.contains(entry.id) }
    private var accessibleName: String { entry.title + (entry.subtitle.isEmpty ? "" : ", " + entry.subtitle) }
    var body: some View {
        Button { choose(.open(entry)) } label: {
            if vm.compact {
                CompactDestination(entry: entry, index: index, selected: index == vm.selection,
                                   hovered: hovered, showNumber: vm.filter.isEmpty, pinned: pinned)
            } else {
                EntryRow(entry: entry, index: index, selected: index == vm.selection,
                         hovered: hovered, filtering: !vm.filter.isEmpty, pinned: pinned)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accessibleName + (pinned ? ", pinned" : "")))
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(Text(index == vm.selection ? "Selected" : ""))
        .accessibilityHint(Text(vm.filter.isEmpty && index < 9 ? "Open link, shortcut \(index + 1)" : "Open link"))
        .help(Text(accessibleName))
        // Hover gives mouse feedback without stealing the keyboard selection
        // when a panel appears, expands, or scrolls under a stationary pointer.
        .onHover { hovered = $0 }
    }
}

private struct CompactDestination: View {
    let entry: PickerEntry
    let index: Int
    let selected: Bool
    let hovered: Bool
    let showNumber: Bool
    let pinned: Bool

    private var title: String {
        switch entry.target {
        case .chromeIncognito: return "Incognito"
        case .browser(BrowserRegistry.chromeBundleID): return "Chrome"
        default: return entry.title
        }
    }

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: entry.icon).resizable().frame(width: 34, height: 34)
                .overlay(alignment: .bottomTrailing) {
                    if let badge = entry.badge {
                        Image(systemName: badge).font(.caption.bold())
                            .padding(2).background(.background, in: Circle()).offset(x: 5, y: 2)
                    }
                }
            Text(title).font(.caption.weight(.medium)).lineLimit(1).truncationMode(.middle)
            HStack(spacing: 5) {
                if pinned { Image(systemName: "pin.fill").foregroundStyle(Color.accentColor) }
                if showNumber && index < 9 { Text("\(index + 1)").monospacedDigit() }
                if selected { Image(systemName: "return").foregroundStyle(Color.accentColor) }
            }
            .font(.caption2).foregroundStyle(.secondary).frame(height: 12)
        }
        .padding(.horizontal, 4).frame(width: 90, height: 84)
        .background(selected ? Color.accentColor.opacity(0.18) : hovered ? Color.primary.opacity(0.06) : .clear,
                    in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }
}
