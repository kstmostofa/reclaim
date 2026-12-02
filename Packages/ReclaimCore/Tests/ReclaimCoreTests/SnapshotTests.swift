import Foundation
import Testing
@testable import ReclaimCore

@Suite struct SnapshotTests {
    func flatten(_ node: FileNode) -> [String] {
        ["\(node.path)|\(node.name)|\(node.isDirectory)|\(node.size)|\(node.fileCount)|\(node.modified.timeIntervalSince1970)|\(node.owner)|\(node.isUnreadable)|\(node.match?.ruleID ?? "-")"]
            + node.children.flatMap(flatten)
    }

    @Test func roundTrip() async throws {
        let fx = try Fixture()
        try fx.file("web/package.json")
        try fx.file("web/node_modules/react/index.js", size: 3_000)
        try fx.file("web/.next/cache/x", size: 5_000)
        try fx.file("films/clip ünïcode.mov", size: 2_000_000)
        try fx.file("deep/a/b/c/d.txt")
        let result = try await DiskScanner.fixture(home: fx.path("home")).scan(root: fx.root)

        let info = ScanSnapshot.Info(startedAt: result.startedAt, duration: result.duration, unreadableFolders: 3,
                                     lastFullScan: result.startedAt, eventID: 123_456_789, eventDatabase: "DB",
                                     configuration: "config")
        let url = URL(fileURLWithPath: fx.path("cache/scan.bin"))
        try ScanSnapshot(info: info, root: result.root).write(to: url)
        let loaded = try ScanSnapshot.read(from: url)

        #expect(loaded.info == info)
        #expect(flatten(loaded.root) == flatten(result.root))
        #expect(loaded.result.suggestions().map(\.match) == result.suggestions().map(\.match))
    }

    @Test func rejectsOtherFiles() throws {
        let fx = try Fixture()
        try fx.file("junk.bin", size: 100)
        #expect(throws: (any Error).self) { try ScanSnapshot.read(from: URL(fileURLWithPath: fx.path("junk.bin"))) }
        // A snapshot cut short.
        let root = FileNode(name: "r", path: fx.root, isDirectory: true, size: 10, fileCount: 1, modified: Date())
        let info = ScanSnapshot.Info(startedAt: Date(), duration: 1, unreadableFolders: 0, lastFullScan: Date(),
                                     eventID: 1, eventDatabase: "", configuration: "")
        let url = URL(fileURLWithPath: fx.path("s.bin"))
        try ScanSnapshot(info: info, root: root).write(to: url)
        let data = try Data(contentsOf: url)
        try data.prefix(data.count - 3).write(to: url)
        #expect(throws: (any Error).self) { try ScanSnapshot.read(from: url) }
    }

    /// The launch path: a scan is saved with the event ID it is current to, changes happen while nothing watches,
    /// and replaying events since that ID finds them, so a rescan matches a full scan.
    @Test func replaysChangesMadeWhileNotWatching() async throws {
        let fx = try Fixture()
        try fx.file("web/package.json")
        try fx.file("web/src/a.ts")
        try fx.file("old/node_modules/x/index.js", size: 2_000)
        try fx.file("old/package.json")
        let scanner = DiskScanner.fixture(home: fx.path("home"))
        let watching = ChangeTracker()
        watching.start(watching: fx.root)
        let first = try await scanner.scan(root: fx.root)
        let savedThrough = watching.consumedThrough
        watching.stop()
        #expect(savedThrough > 0)
        #expect(ScanSnapshot.eventDatabase(for: fx.root) != nil)

        try fx.file("web/.next/cache/x", size: 3_000)
        try FileManager.default.removeItem(atPath: fx.path("old/node_modules"))
        try await Task.sleep(for: .seconds(1.5))

        let tracker = ChangeTracker()
        tracker.start(watching: fx.root, since: savedThrough)
        #expect(await tracker.waitForHistory(timeout: .seconds(20)))
        tracker.flush()
        let changes = tracker.take()
        tracker.stop()
        #expect(!changes.needsFullScan)

        let incremental = try await scanner.rescan(first, changedFolders: changes.folders)
        let full = try await scanner.scan(root: fx.root)
        #expect(incremental.suggestions().map(\.path).sorted() == full.suggestions().map(\.path).sorted(), "\(changes.folders)")
        #expect(incremental.root.size == full.root.size)
    }
}

@Suite struct SpaceChangeTests {
    let now = Date(timeIntervalSince1970: 1_000_000_000)

    func sample(daysAgo: Double, free: Int64) -> SpaceSample {
        SpaceSample(date: now.addingTimeInterval(-daysAgo * 86_400), free: free, total: 1_000)
    }

    @Test func comparesWithTheSampleNearestAWeekAgo() {
        let samples = [sample(daysAgo: 30, free: 900), sample(daysAgo: 7.2, free: 500), sample(daysAgo: 6, free: 450),
                       sample(daysAgo: 0.1, free: 300)]
        let change = SpaceChange.over(7 * 86_400, in: samples, now: now)
        #expect(change?.from.free == 500)
        #expect(change?.freed == -200)
    }

    @Test func needsEnoughHistory() {
        #expect(SpaceChange.over(7 * 86_400, in: [], now: now) == nil)
        #expect(SpaceChange.over(7 * 86_400, in: [sample(daysAgo: 1, free: 5)], now: now) == nil)
        #expect(SpaceChange.over(7 * 86_400, in: [sample(daysAgo: 2, free: 5), sample(daysAgo: 0, free: 9)], now: now) == nil)
        #expect(SpaceChange.over(7 * 86_400, in: [sample(daysAgo: 4, free: 5), sample(daysAgo: 0, free: 9)], now: now)?.freed == 4)
    }
}
