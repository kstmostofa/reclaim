import Foundation
import ReclaimCore

/// The command's version; scripts/release.sh checks it matches the app's.
public let reclaimVersion = "1.3.0"

/// Runs a parsed command, writing to standard output and error. Returns the exit status.
public struct Runner {
    public var home = NSHomeDirectory()
    public var preferences: () -> AppPreferences = { AppPreferences.load() }
    /// True when a person can answer questions; false in scripts and pipes.
    public var isInteractive = isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1
    public var showsProgress = isatty(STDERR_FILENO) == 1
    public var history = HistoryLog()
    public var readLine: () -> String? = { Swift.readLine() }
    public var out: (String) -> Void = { print($0) }
    /// Writes without a line break, for the yes/no question.
    public var prompt: (String) -> Void = { FileHandle.standardOutput.write(Data($0.utf8)) }
    public var err: (String) -> Void = { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }

    public init() {}

    public func run(_ command: Command) async -> Int32 {
        do {
            switch command {
            case .help(let topic):
                out(Help.text(for: topic))
                return 0
            case .version:
                out("reclaim \(reclaimVersion)")
                return 0
            case .scan(let args):
                return try await scan(args)
            case .clean(let args):
                return try await clean(args)
            case .projects(let args):
                return try await projects(args)
            }
        } catch let error as UsageError {
            err("reclaim: \(error.message)")
            return 2
        } catch {
            err("reclaim: \(error.localizedDescription)")
            return 1
        }
    }

    // MARK: Scan

    func scan(_ args: ScanArguments) async throws -> Int32 {
        let prefs = args.useAppSettings ? preferences() : AppPreferences()
        let (root, result) = try await runScan(path: args.path, wholeDisk: args.wholeDisk, prefs: prefs, quiet: args.json)
        let suggestions = result.suggestions()
            .filter { !prefs.hidden.contains($0) && $0.level <= args.maxLevel }
        if args.json {
            out(try JSONOutput.scan(root: root, result: result, suggestions: suggestions))
            return 0
        }
        printSummary(root: root, result: result, suggestions: suggestions)
        let listed = args.limit.map { Array(suggestions.prefix($0)) } ?? suggestions
        if !listed.isEmpty {
            out("")
            out(args.limit != nil && suggestions.count > listed.count
                ? "Largest \(listed.count) of \(suggestions.count):" : "All \(suggestions.count):")
            for s in listed { out(row(s)) }
        }
        let safe = suggestions.filter { $0.level == .safe }
        if !safe.isEmpty {
            out("")
            out("Run reclaim clean\(args.path.map { " " + shellQuoted($0) } ?? (args.wholeDisk ? " --disk" : "")) to delete the \(Format.size(total(safe))) of Safe items.")
        }
        return 0
    }

    // MARK: Clean

    func clean(_ args: CleanArguments) async throws -> Int32 {
        let prefs = args.useAppSettings ? preferences() : AppPreferences()
        let (root, result) = try await runScan(path: args.path, wholeDisk: args.wholeDisk, prefs: prefs, quiet: args.json)
        var candidates = result.suggestions()
        if let days = args.staleProjectDays {
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
            let stale = ProjectGrouper.projects(from: candidates.filter { !prefs.hidden.contains($0) }, tree: result.root, home: home)
                .filter { $0.lastActivity < cutoff }
            candidates = stale.flatMap(\.items)
        }
        let (items, skipped) = Self.cleanable(from: candidates, args: args, hidden: prefs.hidden)
        let toTrash = args.moveToTrash ?? prefs.moveToTrash

        if items.isEmpty {
            if args.json { out(try JSONOutput.clean(report: nil, planned: [], skipped: skipped, dryRun: args.dryRun)) }
            else { out("Nothing to clean in \(abbreviated(root)).") }
            return 0
        }
        if args.json && !args.dryRun && !args.assumeYes {
            throw UsageError("--json needs --yes or --dry-run, since it can't ask first.")
        }
        if !args.json {
            out("\(args.dryRun ? "Would \(toTrash ? "move to the Trash" : "delete")" : (toTrash ? "To move to the Trash" : "To delete")): \(items.count) items, \(Format.size(total(items)))")
            for s in items { out(row(s)) }
            if !skipped.isEmpty {
                out("")
                out("Skipped \(skipped.count) items owned by root or another user; delete them from the app with its helper.")
            }
        }
        if args.dryRun {
            if args.json { out(try JSONOutput.clean(report: nil, planned: items, skipped: skipped, dryRun: true)) }
            return 0
        }
        if !args.assumeYes {
            guard isInteractive else {
                throw UsageError("Not run from a terminal, so it can't ask. Pass --yes to delete, or --dry-run to look.")
            }
            out("")
            out("\(toTrash ? "Move" : "Delete") \(items.count) items, \(Format.size(total(items)))\(toTrash ? " to the Trash" : " permanently")? [y/N] ", terminator: false)
            guard let answer = readLine()?.trimmingCharacters(in: .whitespaces).lowercased(), answer == "y" || answer == "yes" else {
                out("Nothing deleted.")
                return 0
            }
        }

        let deleter = Deleter(mode: toTrash ? .trash : .permanent)
        let showProgress = showsProgress && !args.json
        let verb = toTrash ? "Moving" : "Deleting"
        let count = items.count
        let report = await deleter.delete(items.map(\.deletionItem)) { done, _ in
            if showProgress {
                FileHandle.standardError.write(Data("\r\u{1B}[2K\(verb) \(done) of \(count)…".utf8))
            }
        }
        if showsProgress && !args.json { FileHandle.standardError.write(Data("\r\u{1B}[2K".utf8)) }
        try? history.append(report)

        if args.json {
            out(try JSONOutput.clean(report: report, planned: items, skipped: skipped, dryRun: false))
        } else {
            let done = report.outcomes.count - report.failures.count
            out("\(toTrash ? "Moved" : "Deleted") \(done) items, \(toTrash ? "" : "freeing ")\(Format.size(report.freedBytes))\(toTrash ? " to the Trash" : "").")
            for failure in report.failures {
                out("  Couldn't remove \(abbreviated(failure.item.path)): \(failure.error ?? "")")
            }
        }
        return report.failures.isEmpty ? 0 : 1
    }

    // MARK: Projects

    func projects(_ args: ProjectArguments) async throws -> Int32 {
        let prefs = args.useAppSettings ? preferences() : AppPreferences()
        let (root, result) = try await runScan(path: args.path, wholeDisk: args.wholeDisk, prefs: prefs, quiet: args.json)
        var projects = ProjectGrouper.projects(from: result.suggestions().filter { !prefs.hidden.contains($0) },
                                               tree: result.root, home: home)
        if let days = args.staleDays {
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
            projects = projects.filter { $0.lastActivity < cutoff }
        }
        if args.json {
            out(try JSONOutput.projects(projects))
            return 0
        }
        guard !projects.isEmpty else {
            out(args.staleDays == nil ? "No projects with build output or dependencies in \(abbreviated(root))."
                                      : "No projects untouched for \(args.staleDays!) days in \(abbreviated(root)).")
            return 0
        }
        out("\(projects.count) projects, \(Format.size(projects.reduce(0) { $0 + $1.size })):")
        out("  \(pad("Total", 10)) \(pad("Safe", 10)) \(pad("Last activity", 16)) Project")
        for project in projects {
            out("  \(pad(Format.size(project.size), 10)) \(pad(Format.size(project.size(atMost: .safe)), 10)) "
                + "\(pad(project.lastActivity.formatted(.relative(presentation: .named)), 16)) \(abbreviated(project.path))")
        }
        if args.staleDays == nil {
            out("")
            out("Clean projects nobody has touched for 6 months with reclaim clean --stale-projects 180.")
        }
        return 0
    }

    /// The suggestions `clean` deletes, and those it skips because only the helper can delete them.
    static func cleanable(from suggestions: [Suggestion], args: CleanArguments, hidden: HiddenSuggestions,
                          now: Date = Date()) -> (items: [Suggestion], skipped: [Suggestion]) {
        let cutoff = args.untouchedDays.map { now.addingTimeInterval(-Double($0) * 86_400) }
        let wanted = suggestions.filter { s in
            s.level <= args.maxLevel && s.level != .personal && !hidden.contains(s)
                && (cutoff.map { s.modified < $0 } ?? true)
        }
        return (wanted.filter(\.isDeletableByUser), wanted.filter { !$0.isDeletableByUser })
    }

    // MARK: Scanning

    private func runScan(path: String?, wholeDisk: Bool, prefs: AppPreferences, quiet: Bool) async throws -> (String, ScanResult) {
        let root = wholeDisk ? DiskScanner.dataVolumePath : resolve(path ?? home)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw UsageError("\(path ?? root) isn't a folder.")
        }
        var options = ScanOptions()
        options.excludedPaths = Set(prefs.excludedFolders)
        // Without Full Disk Access for this terminal, these folders would raise a permission dialog each.
        let fullAccess = PrivacyAccess.hasFullDiskAccess(home: home)
        options.excludedPaths.formUnion(fullAccess ? PrivacyAccess.alwaysPromptingLocations(home: home)
                                                   : PrivacyAccess.promptingLocations(home: home))
        let rules = RuleSet.defaults(home: home, custom: prefs.customRules, downloadsAgeDays: prefs.downloadsAgeDays)
        let scanner = DiskScanner(rules: rules, options: options)
        let progress = ScanProgress()
        let showProgress = showsProgress && !quiet
        let shownRoot = abbreviated(root)
        let poller = Task {
            guard showProgress else { return }
            while !Task.isCancelled {
                let p = progress.snapshot
                FileHandle.standardError.write(Data("\r\u{1B}[2KScanning \(shownRoot): \(Format.count(p.files)) files…".utf8))
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        let result = try await scanner.scan(root: root, progress: progress)
        poller.cancel()
        if showsProgress && !quiet { FileHandle.standardError.write(Data("\r\u{1B}[2K".utf8)) }
        if !fullAccess && !quiet {
            err("Note: this terminal has no Full Disk Access, so Desktop, Documents, Downloads and other apps' data were skipped.")
        }
        return (root, result)
    }

    private func resolve(_ path: String) -> String {
        let expanded = (path as NSString).expandingTildeInPath
        let absolute = expanded.hasPrefix("/") ? expanded
            : (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent(expanded)
        // Removes . and .. only. standardizingPath and standardizedFileURL also drop /private from /private/var,
        // which would stop the paths matching what the app recorded.
        var parts: [Substring] = []
        for part in absolute.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": _ = parts.popLast()
            default: parts.append(part)
            }
        }
        return "/" + parts.joined(separator: "/")
    }

    // MARK: Output

    private func printSummary(root: String, result: ScanResult, suggestions: [Suggestion]) {
        out("Scanned \(abbreviated(root)): \(Format.size(result.root.size)) in \(String(format: "%.1f", result.duration)) s")
        guard !suggestions.isEmpty else {
            out("Nothing to suggest.")
            return
        }
        out("Reclaimable: \(Format.size(total(suggestions))) in \(suggestions.count) items")
        for level in SafetyLevel.allCases {
            let some = suggestions.filter { $0.level == level }
            if !some.isEmpty { out("  \(pad(level.title, 10)) \(pad(Format.size(total(some)), 10)) \(some.count) items") }
        }
        out("")
        out("By kind:")
        let kinds = Dictionary(grouping: suggestions, by: \.category)
            .sorted { total($0.value) > total($1.value) }
        for (category, items) in kinds {
            out("  \(pad(category.title, 20)) \(pad(Format.size(total(items)), 10)) \(items.count) items")
        }
    }

    private func row(_ s: Suggestion) -> String {
        "  \(pad(Format.size(s.size), 10)) \(pad(s.level.title, 9)) \(pad(s.match.title, 28)) \(abbreviated(s.path))"
    }

    private func out(_ text: String, terminator: Bool) {
        if terminator { out(text) } else { prompt(text) }
    }

    private func total(_ items: [Suggestion]) -> Int64 { items.reduce(0) { $0 + $1.size } }

    private func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    private func abbreviated(_ path: String) -> String {
        path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    private func shellQuoted(_ path: String) -> String {
        path.allSatisfy { $0.isLetter || $0.isNumber || "/._-~".contains($0) } ? path : "'\(path.replacingOccurrences(of: "'", with: "'\\''"))'"
    }
}

enum Format {
    /// Formatters are safe to use from any thread once configured.
    nonisolated(unsafe) private static let sizeFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    static func size(_ bytes: Int64) -> String { sizeFormatter.string(fromByteCount: bytes) }
    static func count(_ n: Int) -> String { n.formatted(.number) }
}

/// Machine-readable output for scripts.
enum JSONOutput {
    struct Item: Encodable {
        var path: String
        var size: Int64
        var level: String
        var kind: String
        var rule: String
        var title: String
        var reason: String
        var afterDeleting: String
        var modified: Date
        var needsHelper: Bool

        init(_ s: Suggestion) {
            path = s.path
            size = s.size
            level = s.level.rawValue
            kind = s.category.rawValue
            rule = s.match.ruleID
            title = s.match.title
            reason = s.match.reason
            afterDeleting = s.match.consequence
            modified = s.modified
            needsHelper = !s.isDeletableByUser
        }
    }

    struct Scan: Encodable {
        var root: String
        var scannedBytes: Int64
        var seconds: Double
        var unreadableFolders: Int
        var reclaimableBytes: Int64
        var suggestions: [Item]
    }

    struct Failure: Encodable {
        var path: String
        var error: String
    }

    struct Clean: Encodable {
        var dryRun: Bool
        var mode: String?
        var planned: [Item]
        var skippedNeedsHelper: [Item]
        var freedBytes: Int64
        var removed: [String]
        var failed: [Failure]
    }

    struct ProjectEntry: Encodable {
        var path: String
        var name: String
        var sizeBytes: Int64
        var safeBytes: Int64
        var lastChanged: Date
        var lastCommit: Date?
        var items: [Item]
    }

    static func projects(_ projects: [Project]) throws -> String {
        try encode(projects.map {
            ProjectEntry(path: $0.path, name: $0.name, sizeBytes: $0.size, safeBytes: $0.size(atMost: .safe),
                         lastChanged: $0.lastChanged, lastCommit: $0.lastCommit, items: $0.items.map(Item.init))
        })
    }

    static func scan(root: String, result: ScanResult, suggestions: [Suggestion]) throws -> String {
        try encode(Scan(root: root, scannedBytes: result.root.size, seconds: result.duration,
                        unreadableFolders: result.unreadableFolders,
                        reclaimableBytes: suggestions.reduce(0) { $0 + $1.size }, suggestions: suggestions.map(Item.init)))
    }

    static func clean(report: DeletionReport?, planned: [Suggestion], skipped: [Suggestion], dryRun: Bool) throws -> String {
        try encode(Clean(
            dryRun: dryRun, mode: report?.mode.rawValue, planned: planned.map(Item.init), skippedNeedsHelper: skipped.map(Item.init),
            freedBytes: report?.freedBytes ?? 0,
            removed: report?.outcomes.filter(\.succeeded).map(\.item.path) ?? [],
            failed: report?.failures.map { Failure(path: $0.item.path, error: $0.error ?? "") } ?? []
        ))
    }

    private static func encode(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}
