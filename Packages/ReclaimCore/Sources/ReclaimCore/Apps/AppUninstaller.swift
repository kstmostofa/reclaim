import Foundation

/// An app that can be uninstalled.
public struct InstalledApp: Sendable, Identifiable, Hashable {
    public let path: String
    public let name: String
    public let bundleID: String
    public let version: String?
    /// When the app was last opened, as Spotlight recorded it.
    public let lastUsed: Date?
    /// Installed from the Mac App Store.
    public let isFromAppStore: Bool

    public var id: String { path }

    public init(path: String, name: String, bundleID: String, version: String?, lastUsed: Date?, isFromAppStore: Bool) {
        self.path = path
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.lastUsed = lastUsed
        self.isFromAppStore = isFromAppStore
    }
}

/// A file or folder an app left in the Library, or the app itself.
public struct AppFile: Sendable, Identifiable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case app, applicationSupport, caches, preferences, container, groupContainer, savedState, logs, webData,
             launchAgent, scripts

        public var title: String {
            switch self {
            case .app: "Application"
            case .applicationSupport: "Application Support"
            case .caches: "Caches"
            case .preferences: "Preferences"
            case .container: "Container"
            case .groupContainer: "Shared container"
            case .savedState: "Saved window state"
            case .logs: "Logs"
            case .webData: "Web data and cookies"
            case .launchAgent: "Launch agent"
            case .scripts: "Scripts"
            }
        }
    }

    public let path: String
    public let kind: Kind
    public let size: Int64
    /// True when it was found by the app's name rather than its identifier, which is less certain.
    public let matchedByName: Bool

    public var id: String { path }

    public init(path: String, kind: Kind, size: Int64, matchedByName: Bool = false) {
        self.path = path
        self.kind = kind
        self.size = size
        self.matchedByName = matchedByName
    }

    public func deletionItem(appName: String) -> DeletionItem {
        DeletionItem(path: path, size: size, title: kind == .app ? appName : "\(appName): \(kind.title)",
                     category: .appLeftovers, level: .personal)
    }
}

public enum AppUninstaller {
    /// Apps in /Applications (and folders in it, such as /Applications/Adobe Photoshop) and ~/Applications.
    /// Apple's own apps and `excluding` (Reclaim itself) are left out. Sorted by name.
    public static func installedApps(home: String = NSHomeDirectory(), excluding: Set<String> = []) -> [InstalledApp] {
        let fm = FileManager.default
        var paths: [String] = []
        for folder in ["/Applications", home + "/Applications"] {
            for name in (try? fm.contentsOfDirectory(atPath: folder)) ?? [] where !name.hasPrefix(".") {
                let path = folder + "/" + name
                if name.hasSuffix(".app") {
                    paths.append(path)
                } else if EntryStat.lstat(path)?.isDirectory == true {
                    for inner in (try? fm.contentsOfDirectory(atPath: path)) ?? [] where inner.hasSuffix(".app") {
                        paths.append(path + "/" + inner)
                    }
                }
            }
        }
        var seen = Set<String>()
        return paths.compactMap { path -> InstalledApp? in
            guard EntryStat.lstat(path)?.isDirectory == true, let bundle = Bundle(path: path),
                  let id = bundle.bundleIdentifier, !id.lowercased().hasPrefix("com.apple."), !excluding.contains(id),
                  seen.insert(path).inserted
            else { return nil }
            return make(path: path, bundle: bundle, id: id, home: home)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The app at `path` if it is one, for apps dropped onto the window.
    public static func app(at path: String, home: String = NSHomeDirectory()) -> InstalledApp? {
        guard path.hasSuffix(".app"), let bundle = Bundle(path: path), let id = bundle.bundleIdentifier else { return nil }
        return make(path: path, bundle: bundle, id: id, home: home)
    }

    private static func make(path: String, bundle: Bundle, id: String, home: String) -> InstalledApp {
        let info = bundle.infoDictionary ?? [:]
        func text(_ key: String) -> String? {
            (info[key] as? String).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        }
        let name = text("CFBundleDisplayName") ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return InstalledApp(
            path: path, name: name, bundleID: id, version: text("CFBundleShortVersionString"),
            lastUsed: lastUsed(path: path, bundleID: id, home: home),
            isFromAppStore: FileManager.default.fileExists(atPath: path + "/Contents/_MASReceipt/receipt")
        )
    }

    /// When the app was last opened: Spotlight's record, or, since Spotlight often has none (after an update, for
    /// one), the last time the app wrote its preferences or data, which apps do whenever they run.
    static func lastUsed(path: String, bundleID: String, home: String) -> Date? {
        let spotlight = NSMetadataItem(url: URL(fileURLWithPath: path))?.value(forAttribute: "kMDItemLastUsedDate") as? Date
        let library = home + "/Library/"
        let traces = [
            "Preferences/\(bundleID).plist", "Containers/\(bundleID)/Data/Library/Preferences/\(bundleID).plist",
            "Containers/\(bundleID)", "Application Support/\(bundleID)", "Saved Application State/\(bundleID).savedState",
            "HTTPStorages/\(bundleID)",
        ].compactMap { EntryStat.lstat(library + $0)?.modified }
        return ([spotlight].compactMap { $0 } + traces).max()
    }

    /// The app and everything it keeps in your Library, found by its bundle identifier (and its extensions', which
    /// extend it, such as com.foo.App.ShareExtension) and, in a few folders, by its exact name. Each is measured.
    /// `otherApps` are the identifiers of every other installed app, whose own files are never included.
    public static func files(of app: InstalledApp, home: String = NSHomeDirectory(),
                             otherApps: Set<String> = []) -> [AppFile] {
        let id = app.bundleID.lowercased()
        // Apps whose identifiers extend this one's, such as a separately installed com.foo.App.Helper.
        let others = Set(otherApps.map { $0.lowercased() }.filter { $0.hasPrefix(id + ".") })
        let library = home + "/Library"
        let fm = FileManager.default
        var found: [String: AppFile] = [:]

        /// True for the app's identifier, or one extending it that isn't another installed app's.
        func belongs(_ identifier: String) -> Bool {
            let lower = identifier.lowercased()
            guard lower == id || lower.hasPrefix(id + ".") else { return false }
            return !others.contains { lower == $0 || lower.hasPrefix($0 + ".") }
        }

        func add(_ path: String, _ kind: AppFile.Kind, byName: Bool = false) {
            guard found[path] == nil, EntryStat.lstat(path) != nil else { return }
            found[path] = AppFile(path: path, kind: kind, size: SizeMeasurer.allocatedSize(of: path), matchedByName: byName)
        }

        /// Entries of `folder` whose name, less `suffix`, is the app's identifier.
        func byIdentifier(in folder: String, suffix: String = "", _ kind: AppFile.Kind) {
            for name in (try? fm.contentsOfDirectory(atPath: folder)) ?? [] {
                var stem = name
                if !suffix.isEmpty {
                    guard stem.lowercased().hasSuffix(suffix.lowercased()) else { continue }
                    stem = String(stem.dropLast(suffix.count))
                }
                if belongs(stem) { add(folder + "/" + name, kind) }
            }
        }

        add(app.path, .app)
        byIdentifier(in: library + "/Application Support", .applicationSupport)
        byIdentifier(in: library + "/Caches", .caches)
        byIdentifier(in: library + "/Preferences", suffix: ".plist", .preferences)
        byIdentifier(in: library + "/Containers", .container)
        byIdentifier(in: library + "/Application Scripts", .scripts)
        byIdentifier(in: library + "/Saved Application State", suffix: ".savedState", .savedState)
        byIdentifier(in: library + "/Logs", .logs)
        byIdentifier(in: library + "/HTTPStorages", .webData)
        byIdentifier(in: library + "/HTTPStorages", suffix: ".binarycookies", .webData)
        byIdentifier(in: library + "/WebKit", .webData)
        byIdentifier(in: library + "/Cookies", suffix: ".binarycookies", .webData)
        byIdentifier(in: library + "/LaunchAgents", suffix: ".plist", .launchAgent)
        // Preferences kept per Mac: com.foo.App.<hardware UUID>.plist.
        for name in (try? fm.contentsOfDirectory(atPath: library + "/Preferences/ByHost")) ?? []
        where name.lowercased().hasSuffix(".plist") {
            let parts = (name as NSString).deletingPathExtension.split(separator: ".")
            if parts.count > 1, belongs(parts.dropLast().joined(separator: ".")) {
                add(library + "/Preferences/ByHost/" + name, .preferences)
            }
        }
        // Shared containers are named <team ID>.<identifier> or group.<identifier>.
        for name in (try? fm.contentsOfDirectory(atPath: library + "/Group Containers")) ?? [] {
            let parts = name.split(separator: ".", maxSplits: 1)
            if parts.count == 2, belongs(String(parts[1])) { add(library + "/Group Containers/" + name, .groupContainer) }
        }
        // Folders named after the app itself, when no other app could own them.
        let appName = ((app.path as NSString).lastPathComponent as NSString).deletingPathExtension
        for name in Set([app.name, appName]) where name.count >= 3 && !name.contains("/") && !name.hasPrefix(".") {
            add(library + "/Application Support/" + name, .applicationSupport, byName: true)
            add(library + "/Caches/" + name, .caches, byName: true)
            add(library + "/Logs/" + name, .logs, byName: true)
        }
        let order = Dictionary(uniqueKeysWithValues: AppFile.Kind.allCases.enumerated().map { ($1, $0) })
        return found.values.sorted {
            order[$0.kind]! != order[$1.kind]! ? order[$0.kind]! < order[$1.kind]! : $0.size > $1.size
        }
    }
}
