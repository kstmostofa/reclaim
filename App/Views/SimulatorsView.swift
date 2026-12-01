import ReclaimCore
import SwiftUI

/// Simulator runtimes and simulators whose runtime is gone, removed with Xcode's own simctl.
struct SimulatorsView: View {
    @Environment(AppModel.self) private var model
    @State private var sortOrder = [KeyPathComparator(\SimulatorItem.size, order: .reverse)]
    @State private var selection = Set<SimulatorItem.ID>()

    private var items: [SimulatorItem] { model.simulatorItems ?? [] }

    var body: some View {
        content
            .navigationTitle("Simulators")
            .navigationSubtitle(items.isEmpty ? "" : "\(items.count) \(items.count == 1 ? "item" : "items") · \(Format.size(items.reduce(0) { $0 + $1.size }))")
            .toolbar {
                ToolbarItemGroup {
                    Button("Select All Safe") {
                        model.ticked.formUnion(items.filter { $0.level == .safe }.map(\.path))
                    }
                    .disabled(!items.contains { $0.level == .safe })
                    Button {
                        model.refreshSimulators()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isLoadingSimulators)
                }
            }
            .task {
                if model.simulatorItems == nil { model.refreshSimulators() }
            }
    }

    @ViewBuilder private var content: some View {
        if model.simulatorItems == nil {
            ProgressView("Checking Simulators…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.simulatorError {
            ContentUnavailableView("Couldn't List Simulators", systemImage: "iphone.slash", description: Text(error))
        } else if items.isEmpty {
            ContentUnavailableView(model.isLoadingSimulators ? "Loading…" : "Nothing to Remove", systemImage: "checkmark.circle",
                                   description: Text("No Simulator runtimes you can delete, and no simulators left without their runtime."))
        } else {
            table
        }
    }

    private var table: some View {
        let rows = items.sorted(using: sortOrder)
        return Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("") { item in
                Toggle("Remove \(item.name)", isOn: Binding(
                    get: { model.ticked.contains(item.path) },
                    set: { on in
                        if on { model.ticked.insert(item.path) } else { model.ticked.remove(item.path) }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.checkbox)
            }
            .width(22)

            TableColumn("Name", value: \.name) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.kind.systemImage)
                        .foregroundStyle(.tint)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).lineLimit(1)
                        Text(item.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .help(item.kind.reason)
            }
            .width(min: 200, ideal: 300)

            TableColumn("Kind", value: \.kind.title) { item in
                Text(item.kind.title).foregroundStyle(.secondary)
            }
            .width(min: 120, ideal: 150)

            TableColumn("Last used") { item in
                Text(item.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "—")
                    .foregroundStyle(.secondary)
            }
            .width(min: 100, ideal: 130)

            TableColumn("Size", value: \.size) { item in
                Text(Format.size(item.size)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 64, ideal: 76)

            TableColumn("Safety", value: \.level) { item in
                SafetyBadge(level: item.level)
            }
            .width(min: 70, ideal: 80)
        }
        .contextMenu(forSelectionType: SimulatorItem.ID.self) { ids in
            Button("Tick") { model.ticked.formUnion(ids) }
            Button("Untick") { model.ticked.subtract(ids) }
            if !ids.isEmpty {
                Divider()
                Button(ids.count == 1 ? "Never Suggest This" : "Never Suggest These \(ids.count) Items") {
                    model.hide(paths: ids)
                    model.refreshSimulators()
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if let item = rows.first(where: { selection.contains($0.id) }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.kind.reason)
                        Text("After removing: \(item.kind.consequence)").foregroundStyle(.secondary)
                    }
                } else {
                    Text("Removed with Xcode's simctl. Runtimes in use by a running simulator can't be removed.")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.bar)
        }
    }
}
