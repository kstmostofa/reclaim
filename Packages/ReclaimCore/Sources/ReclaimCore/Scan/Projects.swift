import Foundation

/// A project folder and the build output and dependencies inside it.
public struct Project: Sendable, Identifiable, Hashable {
    public let path: String
    public let name: String
    /// The project's build output and dependencies, largest first.
    public let items: [Suggestion]
    /// The newest change to anything in the project, its build output included.
    public let lastChanged: Date
    /// When HEAD last moved (a commit, checkout or pull), for git repositories.
    public let lastCommit: Date?

    public var id: String { path }
    public var isGitRepository: Bool { lastCommit != nil }
    public var size: Int64 { items.reduce(0) { $0 + $1.size } }

    public func size(atMost level: SafetyLevel) -> Int64 {
        items.filter { $0.level <= level }.reduce(0) { $0 + $1.size }
    }

    /// The later of the last change and the last commit.
    public var lastActivity: Date { max(lastChanged, lastCommit ?? .distantPast) }
}

public enum ProjectGrouper {
    /// Kinds of suggestion that belong to a project rather than to the Mac as a whole.
    public static let projectCategories: Set<SuggestionCategory> = [.buildCache, .dependencies]

    /// Groups project suggestions by the project they belong to: the nearest folder above them holding `.git`,
    /// or else the folder they are in. Anything in the Library or in hidden folders of the home folder belongs to
    /// tools, not projects, and is left out. Largest projects first.
    public static func projects(from suggestions: [Suggestion], tree: FileNode, home: String = NSHomeDirectory()) -> [Project] {
        let excluded = [home + "/Library/", home + "/.", "/Library/", "/System/", "/Applications/", "/opt/", "/usr/"]
        var grouped: [String: (node: FileNode, items: [Suggestion])] = [:]
        for suggestion in suggestions where projectCategories.contains(suggestion.category) {
            guard !excluded.contains(where: suggestion.path.hasPrefix),
                  let chain = DiskScanner.chain(to: suggestion.path, in: tree),
                  chain.last?.path == suggestion.path, chain.count >= 2
            else { continue }
            // From the folder holding the suggestion upwards, the first one with a .git folder.
            let above = chain.dropLast()
            let root = above.reversed().first { node in
                node.children.contains { $0.isDirectory && $0.name == ".git" }
            } ?? above.last!
            grouped[root.path, default: (root, [])].items.append(suggestion)
        }
        return grouped.values.map { node, items in
            Project(path: node.path, name: node.name, items: items.sorted { $0.size > $1.size },
                    lastChanged: node.modified, lastCommit: lastCommit(in: node.path))
        }
        .sorted { $0.size > $1.size }
    }

    /// When HEAD last moved: the time `.git/logs/HEAD` was written, which git updates on every commit, checkout,
    /// merge and pull. Nil when the folder isn't a git repository or keeps no reflog.
    static func lastCommit(in path: String) -> Date? {
        for file in ["/.git/logs/HEAD", "/.git/HEAD"] {
            if let stat = EntryStat.lstat(path + file) { return stat.modified }
        }
        return nil
    }
}
