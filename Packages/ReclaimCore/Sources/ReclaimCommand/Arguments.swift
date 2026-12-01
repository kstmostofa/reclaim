import Foundation
import ReclaimCore

/// What the user asked `reclaim` to do.
public enum Command: Equatable, Sendable {
    case scan(ScanArguments)
    case clean(CleanArguments)
    case help(topic: String?)
    case version
}

public struct ScanArguments: Equatable, Sendable {
    /// Nil means the home folder.
    public var path: String?
    public var wholeDisk = false
    public var json = false
    /// Only suggestions at most this risky.
    public var maxLevel: SafetyLevel = .personal
    /// How many of the largest suggestions to list; nil lists every one.
    public var limit: Int? = 20
    public var useAppSettings = true

    public init() {}
}

public struct CleanArguments: Equatable, Sendable {
    public var path: String?
    public var wholeDisk = false
    public var json = false
    /// Safe only, or Safe and Rebuild. Personal items are only deleted from the app.
    public var maxLevel: SafetyLevel = .safe
    /// Only items nothing has changed for this many days.
    public var untouchedDays: Int?
    public var dryRun = false
    /// Nil follows the app's Move to Trash setting.
    public var moveToTrash: Bool?
    public var assumeYes = false
    public var useAppSettings = true

    public init() {}
}

public struct UsageError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

extension Command {
    /// Parses the arguments after the program name.
    public static func parse(_ arguments: [String]) throws -> Command {
        var args = arguments[...]
        guard let first = args.popFirst() else { return .help(topic: nil) }
        switch first {
        case "-h", "--help", "help":
            return .help(topic: args.first)
        case "-v", "--version", "version":
            return .version
        case "scan":
            if args.contains(where: { $0 == "-h" || $0 == "--help" }) { return .help(topic: "scan") }
            var scan = ScanArguments()
            while let arg = args.popFirst() {
                switch arg {
                case "--json": scan.json = true
                case "--disk": scan.wholeDisk = true
                case "--all": scan.limit = nil
                case "--no-app-settings": scan.useAppSettings = false
                case "--level": scan.maxLevel = try level(args.popFirst(), allowPersonal: true)
                case "--limit":
                    guard let value = args.popFirst().flatMap(Int.init), value > 0 else {
                        throw UsageError("--limit needs a positive number.")
                    }
                    scan.limit = value
                default: try positional(arg, into: &scan.path)
                }
            }
            try checkPath(scan.path, wholeDisk: scan.wholeDisk)
            return .scan(scan)
        case "clean":
            if args.contains(where: { $0 == "-h" || $0 == "--help" }) { return .help(topic: "clean") }
            var clean = CleanArguments()
            while let arg = args.popFirst() {
                switch arg {
                case "--json": clean.json = true
                case "--disk": clean.wholeDisk = true
                case "--dry-run", "-n": clean.dryRun = true
                case "--yes", "-y": clean.assumeYes = true
                case "--trash": clean.moveToTrash = true
                case "--permanent": clean.moveToTrash = false
                case "--no-app-settings": clean.useAppSettings = false
                case "--safe": clean.maxLevel = .safe
                case "--level": clean.maxLevel = try level(args.popFirst(), allowPersonal: false)
                case "--untouched":
                    guard let value = args.popFirst().flatMap(Int.init), value >= 0 else {
                        throw UsageError("--untouched needs a number of days.")
                    }
                    clean.untouchedDays = value
                default: try positional(arg, into: &clean.path)
                }
            }
            try checkPath(clean.path, wholeDisk: clean.wholeDisk)
            return .clean(clean)
        default:
            throw UsageError("Unknown command \(first). Run reclaim help.")
        }
    }

    private static func level(_ value: String?, allowPersonal: Bool) throws -> SafetyLevel {
        guard let value, let level = SafetyLevel(rawValue: value.lowercased()) else {
            throw UsageError("--level needs safe, rebuild\(allowPersonal ? " or personal" : "").")
        }
        if level == .personal && !allowPersonal {
            throw UsageError("Personal items are your own data; delete them from the Reclaim app, where you can review each one.")
        }
        return level
    }

    private static func positional(_ arg: String, into path: inout String?) throws {
        guard !arg.hasPrefix("-") else { throw UsageError("Unknown option \(arg).") }
        guard path == nil else { throw UsageError("Give one folder to scan.") }
        path = arg
    }

    private static func checkPath(_ path: String?, wholeDisk: Bool) throws {
        if path != nil && wholeDisk { throw UsageError("Give a folder or --disk, not both.") }
    }
}

public enum Help {
    public static func text(for topic: String?) -> String {
        switch topic {
        case "scan": scan
        case "clean": clean
        default: general
        }
    }

    static let general = """
    reclaim: find and clean what developer tools leave on your Mac.

    Usage:
      reclaim scan [folder] [options]    List what can be reclaimed. Never deletes anything.
      reclaim clean [folder] [options]   Delete Safe items (or Rebuild items too), after asking.
      reclaim help <command>             Options for one command.
      reclaim version

    Without a folder, both look in your home folder; --disk scans the whole disk.
    Your rules, hidden items and excluded folders from the Reclaim app are used unless you pass
    --no-app-settings. Deletions are recorded in the app's History.
    """

    static let scan = """
    reclaim scan [folder] [options]

    Lists suggestions by category and the largest ones, with their safety level. Never deletes anything.

      --disk               Scan the whole disk instead of a folder.
      --level <level>      Only show items up to safe, rebuild or personal (default: personal, everything).
      --limit <n>          List the n largest suggestions (default 20).
      --all                List every suggestion.
      --json               Print the result as JSON.
      --no-app-settings    Ignore the app's rules, hidden items and excluded folders.
    """

    static let clean = """
    reclaim clean [folder] [options]

    Deletes Safe items: caches and build output that rebuild themselves. Lists them and asks first.

      --level rebuild      Also delete Rebuild items, such as node_modules, which need a reinstall.
                           Personal items are never deleted from the command line.
      --untouched <days>   Only items nothing has changed for this many days.
      --dry-run, -n        Show what would be deleted, and stop.
      --yes, -y            Don't ask. Needed when not run from a terminal.
      --trash              Move to the Trash instead of deleting.
      --permanent          Delete permanently even if the app is set to Move to Trash.
      --disk               Clean the whole disk instead of a folder.
      --json               Print the result as JSON (with --yes or --dry-run).
      --no-app-settings    Ignore the app's rules, hidden items, excluded folders and Trash setting.

    Protected folders are never deleted. Items owned by root need the app's helper and are skipped.
    """
}
