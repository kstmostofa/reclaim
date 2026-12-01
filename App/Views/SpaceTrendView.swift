import Charts
import ReclaimCore
import SwiftUI

/// Free space over the last week, month or year, with the runs that freed space marked.
struct SpaceTrendCard: View {
    @Environment(AppModel.self) private var model
    @AppStorage("spaceTrendRange") private var range = Range.month

    enum Range: String, CaseIterable, Identifiable {
        case week, month, year
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var seconds: TimeInterval {
            switch self {
            case .week: 7 * 86_400
            case .month: 30 * 86_400
            case .year: 365 * 86_400
            }
        }
    }

    var body: some View {
        let trend = SpaceTrend(samples: model.spaceSamples ?? [], range: range.seconds)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Free space").font(.headline)
                    Text(summary(trend)).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Range", selection: $range) {
                    ForEach(Range.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if trend.points.count > 1 {
                chart(trend)
                    .frame(height: 150)
            } else {
                Text("Reclaim notes free space every hour while it is open, and after each scan. The chart fills in over the next few days.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .task {
            if model.spaceSamples == nil { model.loadSpaceSamples() }
            if model.historyRuns == nil { model.loadHistory() }
        }
    }

    private func chart(_ trend: SpaceTrend) -> some View {
        let start = Date().addingTimeInterval(-range.seconds)
        // Days on which a cleanup freed at least 100 MB, marked as thin dashed lines.
        let cleanupDays = Set(runs(since: start).filter { $0.freedBytes >= 100_000_000 }
            .map { Calendar.current.startOfDay(for: $0.startedAt) }).sorted()
        let unit: Calendar.Component = range == .week ? .hour : .day
        return Chart {
            ForEach(trend.points, id: \.date) { point in
                AreaMark(x: .value("Date", point.date, unit: unit), y: .value("Free", gigabytes(point.free)))
                    .foregroundStyle(.tint.opacity(0.12))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Date", point.date, unit: unit), y: .value("Free", gigabytes(point.free)))
                    .foregroundStyle(.tint)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
            }
            ForEach(cleanupDays, id: \.self) { day in
                RuleMark(x: .value("Cleaned", day, unit: .day))
                    .foregroundStyle(.tint.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartXScale(domain: start...Date())
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let gb = value.as(Double.self) { Text("\(Int(gb)) GB").monospacedDigit() }
                }
            }
        }
        .accessibilityLabel("Free space over the last \(range.rawValue)")
    }

    private func gigabytes(_ bytes: Int64) -> Double { Double(bytes) / 1_000_000_000 }

    private func runs(since start: Date) -> [DeletionReport] {
        (model.historyRuns ?? []).filter { $0.startedAt >= start }
    }

    private func summary(_ trend: SpaceTrend) -> String {
        let cleaned = runs(since: Date().addingTimeInterval(-range.seconds)).reduce(Int64(0)) { $0 + $1.freedBytes }
        let cleanedText = cleaned > 0 ? " · \(Format.size(cleaned)) cleaned (dashed lines)" : ""
        guard let change = trend.change else { return "Not enough data yet" + cleanedText }
        let period = "in the last \(range.rawValue)"
        let changeText = abs(change) < 500_000_000 ? "About the same as a \(range.rawValue) ago"
            : change < 0 ? "\(Format.size(-change)) less free \(period)" : "\(Format.size(change)) more free \(period)"
        return changeText + cleanedText
    }
}
