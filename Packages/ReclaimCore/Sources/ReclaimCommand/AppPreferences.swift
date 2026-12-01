import Foundation
import ReclaimCore

/// The Reclaim app's settings that matter to a scan, read from its preferences.
public struct AppPreferences: Sendable {
    public static let appDomain = "io.github.kstmostofa.reclaim"

    public var customRules: [CustomRule] = []
    public var hidden = HiddenSuggestions()
    public var excludedFolders: [String] = []
    public var downloadsAgeDays = OldDownloadsRule.defaultDays
    public var moveToTrash = false

    public init() {}

    /// Reads the app's preferences; defaults when the app has never run.
    public static func load(domain: String = appDomain) -> AppPreferences {
        var prefs = AppPreferences()
        guard let defaults = UserDefaults(suiteName: domain) else { return prefs }
        prefs.customRules = defaults.data(forKey: "customRules")
            .flatMap { try? JSONDecoder().decode([CustomRule].self, from: $0) } ?? []
        prefs.hidden = HiddenSuggestions(
            paths: defaults.stringArray(forKey: "hiddenPaths") ?? [],
            ruleIDs: (defaults.dictionary(forKey: "hiddenRules") ?? [:]).keys
        )
        prefs.excludedFolders = defaults.stringArray(forKey: "excludedFolders") ?? []
        prefs.downloadsAgeDays = defaults.object(forKey: "downloadsAgeDays") as? Int ?? OldDownloadsRule.defaultDays
        prefs.moveToTrash = defaults.bool(forKey: "moveToTrash")
        return prefs
    }
}
