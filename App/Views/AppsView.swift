import AppKit
import ReclaimCore
import SwiftUI

/// Installed apps, to uninstall one together with everything it keeps in the Library.
struct AppsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("appsUnusedMonths") private var unusedMonths = 0
    @State private var sortOrder = [KeyPathComparator(\AppRow.name)]
    @State private var selection: InstalledApp.ID?
    @State private var search = ""
    @State private var isTargeted = false

    private static let ages = [(0, "All apps"), (3, "3 months"), (6, "6 months"), (12, "1 year")]

    /// One table row: the app, its size once measured, and when it was last opened.
    struct AppRow: Identifiable {
        let app: InstalledApp
        let size: Int64
        var id: String { app.id }
        var name: String { app.name }
        /// Never opened sorts as oldest.
        var lastUsed: Date { app.lastUsed ?? .distantPast }
    }

    private var rows: [AppRow] {
        let cutoff = Calendar.current.date(byAdding: .month, value: -unusedMonths, to: Date()) ?? .distantPast
        return (model.apps ?? [])
            .filter { unusedMonths == 0 || ($0.lastUsed ?? .distantPast) < cutoff }
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
                || $0.bundleID.localizedCaseInsensitiveContains(search) }
            .map { AppRow(app: $0, size: model.appSizes[$0.path] ?? 0) }
            .sorted(using: sortOrder)
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            table(rows)
            if let app = model.apps?.first(where: { $0.id == selection }) {
                Divider()
                AppFilesPane(app: app)
                    .id(app.id)
                    .frame(height: 260)
            }
        }
        .navigationTitle("Apps")
        .navigationSubtitle(rows.isEmpty ? "" : "\(rows.count) \(rows.count == 1 ? "app" : "apps") · \(Format.size(rows.reduce(0) { $0 + $1.size }))")
        .searchable(text: $search, placement: .toolbar, prompt: "Filter apps")
        .toolbar {
            ToolbarItemGroup {
                Picker("Not used for", selection: $unusedMonths) {
                    ForEach(Self.ages, id: \.0) { Text($0.0 == 0 ? $0.1 : "Not used for \($0.1)").tag($0.0) }
                }
                .help("Show only apps you haven't used for this long.")
                Button {
                    model.loadApps()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Look for installed apps again")
                .disabled(model.isLoadingApps)
            }
        }
        .overlay {
            if model.apps == nil || model.isLoadingApps && rows.isEmpty {
                ProgressView("Looking for apps…")
            } else if rows.isEmpty {
                ContentUnavailableView("No Matching Apps", systemImage: "square.grid.2x2",
                                       description: Text("Drop an app here to uninstall it."))
            }
        }
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.tint, lineWidth: 2)
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, let app = model.addApp(at: url.path) else { return false }
            unusedMonths = 0
            search = ""
            selection = app.id
            return true
        } isTargeted: { isTargeted = $0 }
        .task {
            if model.apps == nil { model.loadApps() }
            model.refreshRunningApps()
            // `-selectApp <name>` selects that app at launch; used for screenshots.
            if let name = UserDefaults.standard.string(forKey: "selectApp") {
                while model.apps == nil { try? await Task.sleep(for: .milliseconds(100)) }
                selection = model.apps?.first { $0.name == name }?.id
            }
        }
    }

    private func table(_ rows: [AppRow]) -> some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("App", value: \.name) { row in
                HStack(spacing: 8) {
                    AppIcon(path: row.app.path, size: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.app.name).lineLimit(1)
                        Text(row.app.version.map { "Version \($0)" } ?? row.app.bundleID)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .help(row.app.path)
            }
            .width(min: 180, ideal: 260)

            TableColumn("Last used", value: \.lastUsed) { row in
                Text(model.runningBundleIDs.contains(row.app.bundleID.lowercased()) ? "Open now"
                     : row.app.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "Unknown")
                    .foregroundStyle(.secondary)
                    .help(row.app.lastUsed.map { $0.formatted(date: .abbreviated, time: .shortened) }
                          ?? "No record of this app being used.")
            }
            .width(min: 90, ideal: 120)

            TableColumn("Size", value: \.size) { row in
                Text(row.size == 0 ? "…" : Format.size(row.size))
                    .monospacedDigit()
                    .foregroundStyle(row.size == 0 ? .secondary : .primary)
            }
            .width(min: 64, ideal: 80)
        }
        .contextMenu(forSelectionType: InstalledApp.ID.self) { ids in
            if let id = ids.first {
                Button("Reveal in Finder") { model.reveal(id) }
            }
        }
    }
}

/// The selected app's files, each with its own checkbox, and the Uninstall button.
private struct AppFilesPane: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let app: InstalledApp
    @State private var files: [AppFile]?
    @State private var unticked: Set<String> = []
    @State private var confirm = false
    @State private var running = false

    private var chosen: [AppFile] { (files ?? []).filter { !unticked.contains($0.path) } }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            Divider()
            if let files {
                List {
                    ForEach(files) { file in
                        row(file)
                    }
                }
                .listStyle(.plain)
            } else {
                ProgressView("Finding its files…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            running = model.isRunning(app)
            files = await model.files(of: app)
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in
            running = model.isRunning(app)
        }
        .confirmationDialog("Uninstall \(app.name)?", isPresented: $confirm) {
            Button(settings.moveToTrash ? "Move to Trash" : "Uninstall", role: .destructive) {
                let files = chosen
                Task { await model.uninstall(app, files: files) }
            }
        } message: {
            let others = chosen.filter { $0.kind != .app }.count
            let what = chosen.contains { $0.kind == .app }
                ? (others == 0 ? "The app" : "The app and \(others) \(others == 1 ? "item" : "items") it keeps")
                : "\(others) \(others == 1 ? "item" : "items")"
            Text(settings.moveToTrash
                 ? "\(what), \(Format.size(chosen.reduce(0) { $0 + $1.size })) in all, will be moved to the Trash."
                 : "\(what), \(Format.size(chosen.reduce(0) { $0 + $1.size })) in all, will be deleted. This can't be undone.")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            AppIcon(path: app.path, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).font(.headline)
                Text(app.bundleID + (app.isFromAppStore ? " · Mac App Store" : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            if running {
                Text("\(app.name) is open.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Quit \(app.name)") { model.quit(app) }
            }
            Button(chosen.contains { $0.kind == .app } ? "Uninstall…" : "Remove…") { confirm = true }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(files == nil || chosen.isEmpty || running || model.deletion != nil)
                .help(running ? "Quit the app first." : "Remove the ticked items")
        }
    }

    private func row(_ file: AppFile) -> some View {
        HStack(spacing: 10) {
            Toggle("Remove \(file.kind.title)", isOn: Binding(
                get: { !unticked.contains(file.path) },
                set: { on in
                    if on { unticked.remove(file.path) } else { unticked.insert(file.path) }
                }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(file.kind.title)
                    if file.matchedByName {
                        Text("Named after the app")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .help("Found by the app's name rather than its identifier. Check that it is this app's before removing it.")
                    }
                }
                Text(abbreviated(file.path))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(Format.size(file.size))
                .monospacedDigit()
                .frame(minWidth: 70, alignment: .trailing)
        }
        .contextMenu {
            Button("Reveal in Finder") { model.reveal(file.path) }
        }
    }
}

/// An app's Finder icon.
struct AppIcon: View {
    let path: String
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}
