import AppKit
import ReclaimCore
import SwiftUI

/// Every deletion run from the history log: when, how much it freed, and each item with anything that failed.
struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var expanded: Set<Date> = []
    @State private var confirmClear = false

    var body: some View {
        content
            .navigationTitle("History")
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItemGroup {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([model.historyFileURL])
                    } label: {
                        Label("Show Log in Finder", systemImage: "doc.text.magnifyingglass")
                    }
                    .help("Show history.jsonl in Finder")
                    .disabled(!FileManager.default.fileExists(atPath: model.historyFileURL.path))
                    Button {
                        confirmClear = true
                    } label: {
                        Label("Clear History", systemImage: "trash")
                    }
                    .help("Clear History")
                    .disabled(model.historyRuns?.isEmpty ?? true)
                }
            }
            .confirmationDialog("Clear the history?", isPresented: $confirmClear) {
                Button("Clear History", role: .destructive) { model.clearHistory() }
            } message: {
                Text("The record of past runs is removed. Nothing on your disk changes.")
            }
            .task {
                // Reloaded each time, so runs of the reclaim command in Terminal show up too.
                model.loadHistory()
            }
    }

    private var runs: [DeletionReport] { model.historyRuns ?? [] }

    private var subtitle: String {
        guard !runs.isEmpty else { return "" }
        return "\(Format.count(runs.count)) \(runs.count == 1 ? "run" : "runs") · \(Format.size(totalFreed)) reclaimed"
    }

    private var totalFreed: Int64 { runs.reduce(0) { $0 + $1.freedBytes } }

    @ViewBuilder private var content: some View {
        if model.historyRuns == nil {
            ProgressView("Loading…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if runs.isEmpty {
            ContentUnavailableView("No History Yet", systemImage: "clock.arrow.circlepath",
                                   description: Text("Each time you delete or move items to the Trash, the run is recorded here."))
        } else {
            List {
                Section {
                    summary
                }
                ForEach(months, id: \.start) { month in
                    Section {
                        ForEach(month.runs, id: \.startedAt) { run in
                            row(run)
                        }
                    } header: {
                        HStack {
                            Text(month.start, format: .dateTime.month(.wide).year())
                            Spacer()
                            Text(Format.size(month.runs.reduce(0) { $0 + $1.freedBytes }))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    // MARK: Summary

    private var summary: some View {
        let monthStart = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? .distantPast
        let thisMonth = runs.filter { $0.startedAt >= monthStart }.reduce(0) { $0 + $1.freedBytes }
        let items = runs.reduce(0) { $0 + $1.outcomes.filter(\.succeeded).count }
        return HStack(spacing: 0) {
            figure(Format.size(totalFreed), "Reclaimed in total")
            Divider().frame(height: 36)
            figure(Format.size(thisMonth), "This month")
            Divider().frame(height: 36)
            figure(Format.count(items), items == 1 ? "Item removed" : "Items removed")
            Divider().frame(height: 36)
            figure(Format.count(runs.count), runs.count == 1 ? "Run" : "Runs")
        }
        .padding(.vertical, 6)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Runs

    private struct Month {
        var start: Date
        var runs: [DeletionReport]
    }

    /// Runs grouped by calendar month, newest first; `runs` is already newest first.
    private var months: [Month] {
        var result: [Month] = []
        for run in runs {
            let start = Calendar.current.dateInterval(of: .month, for: run.startedAt)?.start ?? run.startedAt
            if result.last?.start == start {
                result[result.count - 1].runs.append(run)
            } else {
                result.append(Month(start: start, runs: [run]))
            }
        }
        return result
    }

    private func row(_ run: DeletionReport) -> some View {
        DisclosureGroup(isExpanded: Binding(
            get: { expanded.contains(run.startedAt) },
            set: { if $0 { expanded.insert(run.startedAt) } else { expanded.remove(run.startedAt) } }
        )) {
            ForEach(Array(run.outcomes.enumerated()), id: \.offset) { _, outcome in
                outcomeRow(outcome)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: run.mode == .trash ? "trash" : "checkmark.circle")
                    .foregroundStyle(.tint)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(run.startedAt, format: .dateTime.weekday(.wide).day().month().hour().minute())
                    Text(detail(run))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !run.failures.isEmpty {
                    Label("\(run.failures.count) failed", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text(Format.size(run.freedBytes))
                    .monospacedDigit()
                    .fontWeight(.medium)
            }
            .padding(.vertical, 2)
        }
    }

    private func detail(_ run: DeletionReport) -> String {
        let done = run.outcomes.filter(\.succeeded).count
        let noun = done == 1 ? "item" : "items"
        return run.mode == .trash ? "\(done) \(noun) moved to the Trash" : "\(done) \(noun) deleted"
    }

    private func outcomeRow(_ outcome: DeletionOutcome) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: outcome.succeeded ? "checkmark" : "xmark")
                .foregroundStyle(outcome.succeeded ? Color.secondary : Color.orange)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(outcome.item.title)
                Text(outcome.item.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                if let error = outcome.error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Text(Format.size(outcome.item.size))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .contextMenu {
            if outcome.item.path.hasPrefix("/") {
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(outcome.item.path, forType: .string)
                }
            }
        }
    }
}
