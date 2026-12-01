import Foundation
import Testing
@testable import ReclaimCore

@Suite struct RescanTests {
    /// A summary of a scan that two scans of the same disk must agree on.
    struct Summary: Equatable {
        var size: Int64
        var files: Int
        var suggestions: [String: String]
        var sizes: [String: Int64]
    }

    func summary(_ result: ScanResult) -> Summary {
        let suggestions = result.suggestions()
        return Summary(
            size: result.root.size, files: result.root.fileCount,
            suggestions: Dictionary(uniqueKeysWithValues: suggestions.map { ($0.path, $0.match.ruleID) }),
            sizes: Dictionary(uniqueKeysWithValues: suggestions.map { ($0.path, $0.size) })
        )
    }

    @Test func incrementalRescanMatchesAFullScan() async throws {
        let fx = try Fixture()
        try fx.file("web/package.json")
        try fx.file("web/.next/cache/x", size: 5_000)
        try fx.file("web/.turbo/x")
        try fx.file("web/node_modules/react/index.js", size: 3_000)
        try fx.file("web/node_modules/react/other.js", size: 3_000)
        try fx.file("lonely/node_modules/x/index.js", size: 2_000)
        try fx.file("deep/a/b/c/small.txt")
        try fx.file("untouched/rust/Cargo.toml")
        try fx.file("untouched/rust/target/debug/app", size: 8_000)

        let scanner = DiskScanner.fixture(home: fx.path("home"))
        let first = try await scanner.scan(root: fx.root)

        // A new project with a build cache.
        try fx.file("proj2/package.json")
        try fx.file("proj2/.next/x", size: 4_000)
        // A package.json appears beside node_modules, so it now matches.
        try fx.file("lonely/package.json")
        // A cache is deleted.
        try FileManager.default.removeItem(atPath: fx.path("web/.turbo"))
        // A big file appears deep down.
        try fx.file("deep/a/b/c/big.bin", size: 2_500_000)
        // A file inside a matched folder goes.
        try FileManager.default.removeItem(atPath: fx.path("web/node_modules/react/other.js"))

        // The folders whose listings changed, as file-change events report them (with a trailing slash).
        let changed: Set<String> = ["", "proj2", "proj2/.next", "lonely", "web", "deep/a/b/c", "web/node_modules/react"]
            .map { fx.path($0) + "/" }
            .reduce(into: []) { $0.insert($1) }
        let incremental = try await scanner.rescan(first, changedFolders: changed)
        let full = try await scanner.scan(root: fx.root)

        #expect(summary(incremental) == summary(full))
        #expect(incremental.suggestion(at: fx.path("lonely/node_modules"))?.match.ruleID == "deps.nodeModules")
        #expect(incremental.suggestion(at: fx.path("web/.turbo")) == nil)
        // Folders nobody touched are reused, not scanned again.
        #expect(incremental.root.node(at: fx.path("untouched")) === first.root.node(at: fx.path("untouched")))
    }

    @Test func nothingChangedOrOutsideTheTree() async throws {
        let fx = try Fixture()
        try fx.file("a/b.txt")
        let scanner = DiskScanner.fixture(home: fx.path("home"))
        let first = try await scanner.scan(root: fx.root)
        let same = try await scanner.rescan(first, changedFolders: ["/Volumes/Elsewhere/x", "/nonexistent/place"])
        #expect(same.root === first.root)
    }

    @Test func changeBelowAFolderNotInTheTreeRereadsItsNearestFolder() async throws {
        let fx = try Fixture()
        try fx.file("a/b.txt")
        let scanner = DiskScanner.fixture(home: fx.path("home"))
        let first = try await scanner.scan(root: fx.root)
        // Created after the scan: the event names the new folder, which the tree doesn't have yet.
        try fx.file("a/new/deeper/c.bin", size: 2_000_000)
        let incremental = try await scanner.rescan(first, changedFolders: [fx.path("a/new/deeper")])
        let full = try await scanner.scan(root: fx.root)
        #expect(summary(incremental) == summary(full))
        #expect(incremental.root.node(at: fx.path("a/new/deeper/c.bin")) != nil)
    }

    /// Real file-system events: make changes in a watched folder, then rescan with what the tracker saw.
    @Test func trackerFeedsRescan() async throws {
        let fx = try Fixture()
        try fx.file("web/package.json")
        try fx.file("web/src/a.ts")
        let scanner = DiskScanner.fixture(home: fx.path("home"))
        let tracker = ChangeTracker()
        tracker.start(watching: fx.root)
        let first = try await scanner.scan(root: fx.root)
        try await Task.sleep(for: .milliseconds(300))

        try fx.file("web/.next/cache/x", size: 3_000)
        try fx.file("web/src/b.ts", size: 2_000_000)
        var changes = ChangeTracker.Changes(folders: [], needsFullScan: false)
        for _ in 0..<40 where !changes.folders.contains(where: { $0.hasSuffix("/web/") || $0.hasSuffix("/web") }) {
            try await Task.sleep(for: .milliseconds(250))
            tracker.flush()
            let more = tracker.take()
            changes.folders.formUnion(more.folders)
            changes.needsFullScan = changes.needsFullScan || more.needsFullScan
        }
        tracker.flush()
        changes.folders.formUnion(tracker.take().folders)
        tracker.stop()
        #expect(!changes.needsFullScan)
        #expect(!changes.folders.isEmpty)

        let incremental = try await scanner.rescan(first, changedFolders: changes.folders)
        let full = try await scanner.scan(root: fx.root)
        #expect(summary(incremental) == summary(full), "\(changes.folders)")
    }
}
