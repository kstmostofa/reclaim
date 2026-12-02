import ReclaimCore
import SwiftUI

/// Every project folder with build output or dependencies, and when it was last worked on, so old projects can be
/// cleaned in one go.
struct ProjectsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("projectsUntouchedMonths") private var untouchedMonths = 0
    @State private var sortOrder = [KeyPathComparator(\Project.size, order: .reverse)]
    @State private var selection: Project.ID?
    @State private var search = ""

    private static let ages = [(0, "Any time"), (1, "1 month"), (3, "3 months"), (6, "6 months"), (12, "1 year")]

    private var rows: [Project] {
        let cutoff = Calendar.current.date(byAdding: .month, value: -untouchedMonths, to: Date()) ?? .distantPast
        return model.projects
            .filter { untouchedMonths == 0 || $0.lastActivity < cutoff }
            .filter { search.isEmpty || $0.path.localizedCaseInsensitiveContains(search) }
            .sorted(using: sortOrder)
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            table(rows)
            if let project = rows.first(where: { $0.id == selection }) {
                Divider()
                ProjectItems(project: project)
                    .frame(height: 190)
            }
        }
        .navigationTitle("Projects")
        .navigationSubtitle(rows.isEmpty ? "" : "\(rows.count) \(rows.count == 1 ? "project" : "projects") · \(Format.size(rows.reduce(0) { $0 + $1.size }))")
        .searchable(text: $search, placement: .toolbar, prompt: "Filter by path")
        .toolbar {
            ToolbarItemGroup {
                Picker("Untouched for", selection: $untouchedMonths) {
                    ForEach(Self.ages, id: \.0) { Text($0.0 == 0 ? $0.1 : "Untouched \($0.1)").tag($0.0) }
                }
                .help("Show only projects nothing has changed in, and no commit was made in, for this long.")
                Menu("Tick") {
                    Button("Safe Items in These Projects") { tick(rows, upTo: .safe) }
                    Button("Safe and Rebuild Items in These Projects") { tick(rows, upTo: .rebuild) }
                    Divider()
                    Button("Untick These Projects") { model.ticked.subtract(rows.flatMap(\.items).map(\.path)) }
                }
                .disabled(rows.isEmpty)
            }
        }
        .overlay {
            if model.projects.isEmpty {
                ContentUnavailableView(model.phase == .scanning ? "Scanning…" : "No Projects Yet", systemImage: "folder.badge.gearshape",
                                       description: Text("Projects appear here after a scan: folders with build output or dependencies, grouped by git repository."))
            } else if rows.isEmpty {
                ContentUnavailableView("No Matching Projects", systemImage: "checkmark.circle",
                                       description: Text("Every project has been worked on more recently than that."))
            }
        }
    }

    private func table(_ rows: [Project]) -> some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("") { project in
                Toggle("Tick \(project.name)", isOn: Binding(
                    get: { !project.items.isEmpty && project.items.allSatisfy { model.ticked.contains($0.path) } },
                    set: { on in
                        let paths = project.items.map(\.path)
                        if on { model.ticked.formUnion(paths) } else { model.ticked.subtract(paths) }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .help("Ticks all of this project's build output and dependencies.")
            }
            .width(22)

            TableColumn("Project", value: \.name) { project in
                HStack(spacing: 8) {
                    Image(systemName: project.isGitRepository ? "folder.fill.badge.gearshape" : "folder.fill")
                        .foregroundStyle(.tint)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(project.name).lineLimit(1)
                        Text(abbreviated((project.path as NSString).deletingLastPathComponent))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .help(project.path)
            }
            .width(min: 160, ideal: 240)

            TableColumn("Last activity", value: \.lastActivity) { project in
                Text(project.lastActivity.formatted(.relative(presentation: .named)))
                    .foregroundStyle(.secondary)
                    .help(project.lastCommit.map { "Last commit or checkout \($0.formatted(date: .abbreviated, time: .shortened))" }
                          ?? "Not a git repository")
            }
            .width(min: 90, ideal: 110)

            TableColumn("Safe") { project in
                size(project.size(atMost: .safe))
            }
            .width(min: 64, ideal: 76)

            TableColumn("Rebuild") { project in
                size(project.size - project.size(atMost: .safe))
            }
            .width(min: 64, ideal: 76)

            TableColumn("Total", value: \.size) { project in
                size(project.size).fontWeight(.medium)
            }
            .width(min: 64, ideal: 80)
        }
        .contextMenu(forSelectionType: Project.ID.self) { ids in
            if let id = ids.first {
                Button("Reveal in Finder") { NSWorkspace.shared.selectFile(id, inFileViewerRootedAtPath: "") }
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(id, forType: .string)
                }
            }
        }
    }

    private func size(_ bytes: Int64) -> Text {
        Text(bytes == 0 ? "—" : Format.size(bytes)).monospacedDigit()
    }

    private func tick(_ projects: [Project], upTo level: SafetyLevel) {
        model.ticked.formUnion(projects.flatMap(\.items).filter { $0.level <= level }.map(\.path))
    }
}

/// The build output and dependencies of one project, each with its own checkbox.
private struct ProjectItems: View {
    @Environment(AppModel.self) private var model
    let project: Project

    var body: some View {
        List {
            ForEach(project.items) { item in
                HStack(spacing: 10) {
                    Toggle("Delete \(item.name)", isOn: Binding(
                        get: { model.ticked.contains(item.path) },
                        set: { on in
                            if on { model.ticked.insert(item.path) } else { model.ticked.remove(item.path) }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.match.title)
                        Text(relative(item.path))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .help(item.match.consequence)
                    Spacer()
                    SafetyBadge(level: item.level)
                    Text(Format.size(item.size))
                        .monospacedDigit()
                        .frame(minWidth: 70, alignment: .trailing)
                }
            }
        }
        .listStyle(.plain)
    }

    /// The item's path inside the project, such as packages/web/node_modules.
    private func relative(_ path: String) -> String {
        path.hasPrefix(project.path + "/") ? String(path.dropFirst(project.path.count + 1)) : abbreviated(path)
    }
}
