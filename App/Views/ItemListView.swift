import ReclaimCore
import SwiftUI

/// A tickable table of suggestions: one category, or Large Files.
struct ItemListView: View {
    @Environment(AppModel.self) private var model
    let title: String
    let items: [Suggestion]
    var emptyMessage = "Nothing here."

    @State private var sortOrder = [KeyPathComparator(\Suggestion.size, order: .reverse)]
    @State private var search = ""
    @State private var selection = Set<Suggestion.ID>()
    /// One setting for every list, so switching category keeps the inspector as it was.
    @AppStorage("showInspector") private var showInspector = true
    /// `-debugToggleInspector YES` flips the inspector every 3 s; used to check its animation in screenshots.
    private let debugToggle = UserDefaults.standard.bool(forKey: "debugToggleInspector")

    private var rows: [Suggestion] {
        let all = items
        let filtered = search.isEmpty ? all : all.filter {
            $0.path.localizedCaseInsensitiveContains(search) || $0.match.title.localizedCaseInsensitiveContains(search)
        }
        return filtered.sorted(using: sortOrder)
    }

    var body: some View {
        let rows = rows
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("") { item in
                Toggle("Delete \(item.name)", isOn: tickBinding(item.path))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
            }
            .width(22)

            TableColumn("Name", value: \.name) { item in
                HStack(spacing: 8) {
                    Image(nsImage: FileIcons.icon(for: item.path))
                        .resizable()
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(item.name).lineLimit(1)
                            if !item.isDeletableByUser && model.helperStatus != .ready {
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(.secondary)
                                    .help("Owned by root or another user. Install the helper in System to delete it.")
                            }
                            if model.belongsToRunningApp(item) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                    .help("This app is running. Quit it before deleting its files.")
                            }
                        }
                        Text(abbreviated((item.path as NSString).deletingLastPathComponent))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(item.path)
                    }
                }
            }
            .width(min: 120, ideal: 250)

            TableColumn("Size", value: \.size) { item in
                Text(Format.size(item.size)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 72, ideal: 80)

            TableColumn("Safety", value: \.level) { item in
                SafetyBadge(level: item.level)
            }
            .width(min: 64, ideal: 76)

            TableColumn("Modified", value: \.modified) { item in
                Text(item.modified, format: .dateTime.year().month().day())
                    .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 90)
        }
        .contextMenu(forSelectionType: Suggestion.ID.self) { ids in
            Button("Tick") { model.ticked.formUnion(ids) }
            Button("Untick") { model.ticked.subtract(ids) }
            if ids.count == 1, let id = ids.first {
                Divider()
                Button("Reveal in Finder") { model.reveal(id) }
            }
            if !ids.isEmpty {
                Divider()
                Button(ids.count == 1 ? "Never Suggest This" : "Never Suggest These \(ids.count) Items") {
                    model.hide(paths: ids)
                }
                if ids.count == 1, let item = items.first(where: { ids.contains($0.id) }), model.canHideRule(of: item) {
                    Button("Never Suggest Any \u{201C}\(item.match.title)\u{201D}") { model.hide(rule: item.match) }
                }
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Filter by name or path")
        .navigationTitle(title)
        .navigationSubtitle("\(rows.count) items · \(Format.size(model.total(of: rows)))")
        .toolbar {
            ToolbarItemGroup {
                Button("Select All Safe") { model.tickAllSafe(in: rows) }
                    .disabled(!rows.contains { $0.level == .safe })
                Button("Deselect All") { model.untick(rows) }
                Button {
                    showInspector.toggle()
                } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
            }
        }
        // The inspector itself is a column of the window (see ContentView); this list only says what is selected.
        .onChange(of: selection, initial: true) { model.inspected = rows.first { selection.contains($0.id) } }
        .onDisappear { model.inspected = nil }
        .task {
            while debugToggle && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                showInspector.toggle()
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView(model.phase == .scanning ? "Scanning…" : "Nothing to Show",
                                       systemImage: "checkmark.circle", description: Text(emptyMessage))
            }
        }
    }

    private func tickBinding(_ path: String) -> Binding<Bool> {
        Binding(
            get: { model.ticked.contains(path) },
            set: { on in
                if on { model.ticked.insert(path) } else { model.ticked.remove(path) }
            }
        )
    }
}

struct SafetyBadge: View {
    let level: SafetyLevel

    var body: some View {
        Text(level.title)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
    }

    private var color: Color {
        switch level {
        case .safe: .green
        case .rebuild: .orange
        case .personal: .purple
        }
    }
}

struct InspectorView: View {
    @Environment(AppModel.self) private var model
    let item: Suggestion?

    var body: some View {
        if let item {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        Image(nsImage: FileIcons.icon(for: item.path))
                            .resizable()
                            .frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name).font(.headline).lineLimit(2)
                            Text(item.match.title).foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        SafetyBadge(level: item.level)
                        Spacer()
                        Text(Format.size(item.size)).font(.title3.weight(.semibold)).monospacedDigit()
                    }
                    if model.belongsToRunningApp(item) {
                        Label("This app is running. Quit it before deleting its files.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.callout)
                    }
                    section("Why it is suggested", item.match.reason)
                    section("After deleting", item.match.consequence)
                    section("Location", item.path)
                        .textSelection(.enabled)
                    section("Last modified", item.modified.formatted(date: .abbreviated, time: .shortened))
                    Button("Reveal in Finder") { model.reveal(item.path) }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ContentUnavailableView("No Selection", systemImage: "sidebar.right",
                                   description: Text("Select an item to see what it is."))
        }
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

func abbreviated(_ path: String) -> String {
    let home = NSHomeDirectory()
    if path == home { return "~" }
    return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
}

@MainActor
enum FileIcons {
    private static let cache = NSCache<NSString, NSImage>()

    static func icon(for path: String) -> NSImage {
        if let cached = cache.object(forKey: path as NSString) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(icon, forKey: path as NSString)
        return icon
    }
}
