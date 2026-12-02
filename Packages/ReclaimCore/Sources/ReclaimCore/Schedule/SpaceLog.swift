import Foundation

/// Free space at one moment, and what a scan found reclaimable then.
public struct SpaceSample: Codable, Sendable, Equatable {
    public var date: Date
    public var free: Int64
    public var total: Int64
    /// Set when the sample was taken right after a scan.
    public var reclaimable: Int64?

    public init(date: Date, free: Int64, total: Int64, reclaimable: Int64? = nil) {
        self.date = date
        self.free = free
        self.total = total
        self.reclaimable = reclaimable
    }
}

/// Free space over time, one JSON line per sample, kept for about a year.
public struct SpaceLog: Sendable {
    public let fileURL: URL
    /// Samples older than this are dropped when the log is compacted.
    public var keep: TimeInterval = 400 * 86_400

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Reclaim", isDirectory: true)
            .appendingPathComponent("space.jsonl")
    }

    public init(fileURL: URL = SpaceLog.defaultURL) {
        self.fileURL = fileURL
    }

    public func append(_ sample: SpaceSample) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var line = try encoder.encode(sample)
        line.append(0x0A)
        let fm = FileManager.default
        try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard fm.fileExists(atPath: fileURL.path) else {
            try line.write(to: fileURL, options: .atomic)
            return
        }
        let handle = try FileHandle(forWritingTo: fileURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    /// Every sample, oldest first. Lines that cannot be read are skipped.
    public func load() -> [SpaceSample] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return data.split(separator: 0x0A)
            .compactMap { try? decoder.decode(SpaceSample.self, from: Data($0)) }
            .sorted { $0.date < $1.date }
    }

    /// Rewrites the log without samples older than `keep`.
    public func compact(now: Date = Date()) throws {
        let cutoff = now.addingTimeInterval(-keep)
        let samples = load()
        guard samples.contains(where: { $0.date < cutoff }) else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var data = Data()
        for sample in samples where sample.date >= cutoff {
            data.append(try encoder.encode(sample))
            data.append(0x0A)
        }
        try data.write(to: fileURL, options: .atomic)
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }
}

/// What the chart shows: one point per day (or per hour for short ranges), and how free space changed.
public struct SpaceTrend: Sendable, Equatable {
    public struct Point: Sendable, Equatable {
        public var date: Date
        public var free: Int64
        public var reclaimable: Int64?
    }

    public var points: [Point]

    /// Buckets `samples` within `range` before `now`: the lowest free space in each bucket, and the latest
    /// reclaimable figure. Days for ranges over three days, hours otherwise.
    public init(samples: [SpaceSample], range: TimeInterval, now: Date = Date(), calendar: Calendar = .current) {
        let start = now.addingTimeInterval(-range)
        let unit: Calendar.Component = range > 3 * 86_400 ? .day : .hour
        var buckets: [Date: Point] = [:]
        for sample in samples where sample.date >= start && sample.date <= now {
            let key = calendar.dateInterval(of: unit, for: sample.date)?.start ?? sample.date
            var point = buckets[key] ?? Point(date: key, free: sample.free, reclaimable: nil)
            point.free = min(point.free, sample.free)
            if let reclaimable = sample.reclaimable { point.reclaimable = reclaimable }
            buckets[key] = point
        }
        points = buckets.values.sorted { $0.date < $1.date }
    }

    /// Free space at the end minus at the start; negative when the disk filled up.
    public var change: Int64? {
        guard let first = points.first, let last = points.last, points.count > 1 else { return nil }
        return last.free - first.free
    }
}

/// How free space changed over a recent stretch of time, from the space log.
public struct SpaceChange: Sendable, Equatable {
    public var from: SpaceSample
    public var to: SpaceSample

    /// Bytes of free space gained; negative when space was used up.
    public var freed: Int64 { to.free - from.free }

    /// From the sample nearest `period` ago to the newest one. Nil without at least two samples, or when the
    /// oldest is too recent to say anything about the period (under half of it).
    public static func over(_ period: TimeInterval, in samples: [SpaceSample], now: Date = Date()) -> SpaceChange? {
        guard let latest = samples.max(by: { $0.date < $1.date }) else { return nil }
        let start = now.addingTimeInterval(-period)
        guard let from = samples.filter({ $0.date < latest.date })
            .min(by: { abs($0.date.timeIntervalSince(start)) < abs($1.date.timeIntervalSince(start)) }),
            latest.date.timeIntervalSince(from.date) >= period / 2
        else { return nil }
        return SpaceChange(from: from, to: latest)
    }
}
