import Foundation
import Testing
@testable import ReclaimCommand
@testable import ReclaimCore

@Suite struct CommandTests {
    @Test func parsesCommands() throws {
        #expect(try Command.parse([]) == .help(topic: nil))
        #expect(try Command.parse(["--version"]) == .version)
        #expect(try Command.parse(["clean", "--help"]) == .help(topic: "clean"))

        guard case .scan(let scan) = try Command.parse(["scan", "~/Sites", "--json", "--level", "rebuild", "--all"]) else {
            Issue.record("not a scan"); return
        }
        #expect(scan.path == "~/Sites" && scan.json && scan.maxLevel == .rebuild && scan.limit == nil)

        guard case .clean(let clean) = try Command.parse(["clean", "--disk", "--level", "rebuild", "--untouched", "7", "-n", "--trash"]) else {
            Issue.record("not a clean"); return
        }
        #expect(clean.wholeDisk && clean.maxLevel == .rebuild && clean.untouchedDays == 7 && clean.dryRun && clean.moveToTrash == true)

        guard case .clean(let stale) = try Command.parse(["clean", "--stale-projects", "180"]),
              case .clean(let staleSafe) = try Command.parse(["clean", "--safe", "--stale-projects", "180"]),
              case .projects(let projects) = try Command.parse(["projects", "~/code", "--stale", "90", "--json"]) else {
            Issue.record("not parsed"); return
        }
        #expect(stale.staleProjectDays == 180 && stale.maxLevel == .rebuild)
        #expect(staleSafe.maxLevel == .safe)
        #expect(projects.path == "~/code" && projects.staleDays == 90 && projects.json)

        #expect(throws: UsageError.self) { try Command.parse(["clean", "--level", "personal"]) }
        #expect(throws: UsageError.self) { try Command.parse(["scan", "a", "b"]) }
        #expect(throws: UsageError.self) { try Command.parse(["scan", "a", "--disk"]) }
        #expect(throws: UsageError.self) { try Command.parse(["scan", "--bogus"]) }
        #expect(throws: UsageError.self) { try Command.parse(["delete"]) }
    }

    @Test func cleanPicksSafeUnhiddenOwnedItems() {
        let now = Date()
        func item(_ path: String, _ level: SafetyLevel, rule: String = "r", days: Double = 30, owned: Bool = true) -> Suggestion {
            Suggestion(path: path, name: path, isDirectory: true, size: 1, modified: now.addingTimeInterval(-days * 86_400),
                       match: RuleMatch(ruleID: rule, title: "t", category: .buildCache, level: level, reason: "", consequence: ""),
                       isDeletableByUser: owned)
        }
        let all = [
            item("/a", .safe), item("/b", .rebuild), item("/c", .personal),
            item("/d", .safe, owned: false), item("/e", .safe, rule: "hidden.rule"), item("/f", .safe),
            item("/g", .safe, days: 0.5),
        ]
        let hidden = HiddenSuggestions(paths: ["/f"], ruleIDs: ["hidden.rule"])

        var args = CleanArguments()
        var picked = Runner.cleanable(from: all, args: args, hidden: hidden, now: now)
        #expect(picked.items.map(\.path) == ["/a", "/g"])
        #expect(picked.skipped.map(\.path) == ["/d"])

        args.maxLevel = .rebuild
        args.untouchedDays = 1
        picked = Runner.cleanable(from: all, args: args, hidden: hidden, now: now)
        #expect(picked.items.map(\.path) == ["/a", "/b"])
    }

    @Test func cleanDeletesAfterYesAndRecordsHistory() async throws {
        let fx = try Fixture()
        try fx.file("home/web/package.json")
        try fx.file("home/web/.next/cache/x", size: 5_000)
        try fx.file("home/web/node_modules/react/index.js")
        try fx.file("home/keep/package.json")
        try fx.file("home/keep/.next/x")

        var runner = Runner()
        runner.home = fx.path("home")
        var prefs = AppPreferences()
        prefs.hidden = HiddenSuggestions(paths: [fx.path("home/keep/.next")])
        runner.preferences = { prefs }
        runner.isInteractive = true
        runner.showsProgress = false
        runner.history = HistoryLog(fileURL: URL(fileURLWithPath: fx.path("history.jsonl")))
        let output = Lines()
        runner.out = { output.append($0) }
        runner.err = { _ in }
        runner.prompt = { _ in }

        // Answering no deletes nothing.
        runner.readLine = { "n" }
        var args = CleanArguments()
        args.path = fx.path("home")
        #expect(await runner.run(.clean(args)) == 0)
        #expect(FileManager.default.fileExists(atPath: fx.path("home/web/.next")))

        // A dry run lists without asking.
        args.dryRun = true
        runner.readLine = { Issue.record("asked during a dry run"); return nil }
        #expect(await runner.run(.clean(args)) == 0)
        #expect(output.text.contains("web/.next"))
        #expect(!output.text.contains("keep/.next"))

        // Yes deletes Safe items only, and records the run.
        args.dryRun = false
        runner.readLine = { "y" }
        #expect(await runner.run(.clean(args)) == 0)
        #expect(!FileManager.default.fileExists(atPath: fx.path("home/web/.next")))
        #expect(FileManager.default.fileExists(atPath: fx.path("home/web/node_modules")))
        #expect(FileManager.default.fileExists(atPath: fx.path("home/keep/.next")))
        #expect(runner.history.load().count == 1)

        // Without a terminal it refuses unless told --yes.
        try fx.file("home/web/.next/again")
        runner.isInteractive = false
        #expect(await runner.run(.clean(args)) == 2)
        #expect(FileManager.default.fileExists(atPath: fx.path("home/web/.next")))
        args.assumeYes = true
        #expect(await runner.run(.clean(args)) == 0)
        #expect(!FileManager.default.fileExists(atPath: fx.path("home/web/.next")))
    }

    @Test func cleanStaleProjectsOnly() async throws {
        let fx = try Fixture()
        let old = Date().addingTimeInterval(-300 * 86_400)
        try fx.file("home/old/package.json", modified: old)
        try fx.file("home/old/node_modules/a/index.js", modified: old)
        try fx.folder("home/old/node_modules/a", modified: old)
        try fx.folder("home/old/node_modules", modified: old)
        try fx.folder("home/old", modified: old)
        try fx.file("home/fresh/package.json")
        try fx.file("home/fresh/node_modules/a/index.js")

        var runner = Runner()
        runner.home = fx.path("home")
        runner.preferences = { AppPreferences() }
        runner.showsProgress = false
        runner.history = HistoryLog(fileURL: URL(fileURLWithPath: fx.path("history.jsonl")))
        runner.out = { _ in }
        runner.err = { _ in }
        var args = CleanArguments()
        args.staleProjectDays = 180
        args.maxLevel = .rebuild
        args.assumeYes = true
        #expect(await runner.run(.clean(args)) == 0)
        #expect(!fx.exists("home/old/node_modules"))
        #expect(fx.exists("home/fresh/node_modules"))
        #expect(fx.exists("home/old/package.json"))
    }

    @Test func scanPrintsJSON() async throws {
        let fx = try Fixture()
        try fx.file("home/rust/Cargo.toml")
        try fx.file("home/rust/target/debug/app", size: 10_000)
        var runner = Runner()
        runner.home = fx.path("home")
        runner.preferences = { AppPreferences() }
        runner.showsProgress = false
        let output = Lines()
        runner.out = { output.append($0) }
        runner.err = { _ in }
        var args = ScanArguments()
        args.json = true
        #expect(await runner.run(.scan(args)) == 0)
        let json = try JSONSerialization.jsonObject(with: Data(output.text.utf8)) as? [String: Any]
        let suggestions = json?["suggestions"] as? [[String: Any]]
        #expect(suggestions?.first?["rule"] as? String == "build.rustTarget")
        #expect(suggestions?.first?["level"] as? String == "safe")
    }
}

/// Collects output lines from a closure.
final class Lines: @unchecked Sendable {
    private(set) var all: [String] = []
    func append(_ line: String) { all.append(line) }
    var text: String { all.joined(separator: "\n") }
}
