import AppKit
import Observation
import ReclaimCore
import SwiftUI

/// Every user preference, stored in UserDefaults.
@MainActor @Observable
final class AppSettings {
    enum Accent: String, CaseIterable, Identifiable {
        case indigo, blue, purple, pink, red, orange, yellow, green, mint, teal, cyan, graphite, custom

        var id: String { rawValue }
        var title: String { rawValue.capitalized }

        var color: Color? {
            switch self {
            case .indigo: .indigo
            case .blue: .blue
            case .purple: .purple
            case .pink: .pink
            case .red: .red
            case .orange: .orange
            case .yellow: .yellow
            case .green: .green
            case .mint: .mint
            case .teal: .teal
            case .cyan: .cyan
            case .graphite: .gray
            case .custom: nil
            }
        }
    }

    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    enum ScanScope: String, CaseIterable, Identifiable {
        case wholeDisk, homeFolder

        var id: String { rawValue }
        var title: String { self == .wholeDisk ? "The whole disk" : "My home folder" }
        var root: String { self == .wholeDisk ? DiskScanner.dataVolumePath : NSHomeDirectory() }
    }

    private let defaults = UserDefaults.standard

    var accent: Accent { didSet { defaults.set(accent.rawValue, forKey: "accent") } }
    var customAccentHex: String { didSet { defaults.set(customAccentHex, forKey: "customAccentHex") } }
    var appearance: Appearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: "appearance")
            applyAppearance()
        }
    }
    var moveToTrash: Bool { didSet { defaults.set(moveToTrash, forKey: "moveToTrash") } }
    var preselectSafe: Bool { didSet { defaults.set(preselectSafe, forKey: "preselectSafe") } }
    var scanScope: ScanScope { didSet { defaults.set(scanScope.rawValue, forKey: "scanScope") } }
    var excludedFolders: [String] { didSet { defaults.set(excludedFolders, forKey: "excludedFolders") } }
    /// Large Files lists files of at least this many megabytes.
    var largeFileThresholdMB: Int { didSet { defaults.set(largeFileThresholdMB, forKey: "largeFileThresholdMB") } }
    var downloadsAgeDays: Int { didSet { defaults.set(downloadsAgeDays, forKey: "downloadsAgeDays") } }
    var showMenuBar: Bool { didSet { defaults.set(showMenuBar, forKey: "showMenuBar") } }
    /// Free space as text next to the menu-bar icon.
    var menuBarShowsFreeSpace: Bool { didSet { defaults.set(menuBarShowsFreeSpace, forKey: "menuBarShowsFreeSpace") } }
    /// A notification once a week with how free space changed and what the last scan found. Off by default.
    var weeklySummary: Bool { didSet { defaults.set(weeklySummary, forKey: "weeklySummary") } }
    var schedule: ScanSchedule { didSet { defaults.set(schedule.rawValue, forKey: "schedule") } }
    /// Off by default: the only time Reclaim deletes something nobody ticked at that moment.
    var autoClean: Bool { didSet { defaults.set(autoClean, forKey: "autoClean") } }
    var lowSpaceWarning: Bool { didSet { defaults.set(lowSpaceWarning, forKey: "lowSpaceWarning") } }
    var lowSpaceThresholdGB: Int { didSet { defaults.set(lowSpaceThresholdGB, forKey: "lowSpaceThresholdGB") } }
    /// Duplicates compares files of at least this many megabytes.
    var duplicateMinimumMB: Int { didSet { defaults.set(duplicateMinimumMB, forKey: "duplicateMinimumMB") } }
    /// Off until the user turns it on: the only time Reclaim uses the network.
    var checkForUpdates: Bool { didSet { defaults.set(checkForUpdates, forKey: "checkForUpdates") } }
    /// True once the user has been asked about update checks, on the welcome screen or after updating.
    var updatePromptShown: Bool { didSet { defaults.set(updatePromptShown, forKey: "updatePromptShown") } }
    /// A release the user chose to skip; scheduled checks don't mention it again.
    var skippedVersion: String? { didSet { defaults.set(skippedVersion, forKey: "skippedVersion") } }
    /// Items never suggested again, by path. They are still scanned, measured and shown in the Disk Map.
    var hiddenPaths: [String] { didSet { defaults.set(hiddenPaths, forKey: "hiddenPaths") } }
    /// Built-in rules whose finds are never suggested, by rule id, with the title to show in Settings.
    var hiddenRules: [String: String] { didSet { defaults.set(hiddenRules, forKey: "hiddenRules") } }
    /// The user's own rules, checked before the built-in ones. These and the hidden items are kept by Restore Default Settings.
    var customRules: [CustomRule] {
        didSet { defaults.set(try? JSONEncoder().encode(customRules), forKey: "customRules") }
    }

    init() {
        accent = Accent(rawValue: defaults.string(forKey: "accent") ?? "") ?? .indigo
        customAccentHex = defaults.string(forKey: "customAccentHex") ?? "#5856D6"
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        moveToTrash = defaults.bool(forKey: "moveToTrash")
        preselectSafe = defaults.object(forKey: "preselectSafe") as? Bool ?? true
        scanScope = ScanScope(rawValue: defaults.string(forKey: "scanScope") ?? "") ?? .wholeDisk
        excludedFolders = defaults.stringArray(forKey: "excludedFolders") ?? []
        largeFileThresholdMB = defaults.object(forKey: "largeFileThresholdMB") as? Int ?? 500
        downloadsAgeDays = defaults.object(forKey: "downloadsAgeDays") as? Int ?? OldDownloadsRule.defaultDays
        duplicateMinimumMB = defaults.object(forKey: "duplicateMinimumMB") as? Int ?? 1
        showMenuBar = defaults.object(forKey: "showMenuBar") as? Bool ?? true
        menuBarShowsFreeSpace = defaults.bool(forKey: "menuBarShowsFreeSpace")
        weeklySummary = defaults.bool(forKey: "weeklySummary")
        schedule = ScanSchedule(rawValue: defaults.string(forKey: "schedule") ?? "") ?? .off
        autoClean = defaults.bool(forKey: "autoClean")
        lowSpaceWarning = defaults.object(forKey: "lowSpaceWarning") as? Bool ?? true
        lowSpaceThresholdGB = defaults.object(forKey: "lowSpaceThresholdGB") as? Int ?? 10
        checkForUpdates = defaults.bool(forKey: "checkForUpdates")
        updatePromptShown = defaults.bool(forKey: "updatePromptShown")
        skippedVersion = defaults.string(forKey: "skippedVersion")
        hiddenPaths = defaults.stringArray(forKey: "hiddenPaths") ?? []
        hiddenRules = defaults.dictionary(forKey: "hiddenRules") as? [String: String] ?? [:]
        customRules = defaults.data(forKey: "customRules").flatMap { try? JSONDecoder().decode([CustomRule].self, from: $0) } ?? []
    }

    var accentColor: Color {
        accent.color ?? Color(hex: customAccentHex) ?? .indigo
    }

    var customAccent: Color {
        get { Color(hex: customAccentHex) ?? .indigo }
        set { customAccentHex = newValue.hexString }
    }

    var largeFileThreshold: Int64 { Int64(largeFileThresholdMB) * 1_000_000 }

    func applyAppearance() {
        NSApp?.appearance = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    func resetToDefaults() {
        for key in ["accent", "customAccentHex", "appearance", "moveToTrash", "preselectSafe", "scanScope",
                    "excludedFolders", "largeFileThresholdMB", "downloadsAgeDays", "duplicateMinimumMB", "showMenuBar", "menuBarShowsFreeSpace", "weeklySummary", "schedule", "autoClean",
                    "lowSpaceWarning", "lowSpaceThresholdGB", "checkForUpdates", "skippedVersion"] {
            defaults.removeObject(forKey: key)
        }
        let fresh = AppSettings()
        accent = fresh.accent
        customAccentHex = fresh.customAccentHex
        appearance = fresh.appearance
        moveToTrash = fresh.moveToTrash
        preselectSafe = fresh.preselectSafe
        scanScope = fresh.scanScope
        excludedFolders = fresh.excludedFolders
        largeFileThresholdMB = fresh.largeFileThresholdMB
        downloadsAgeDays = fresh.downloadsAgeDays
        duplicateMinimumMB = fresh.duplicateMinimumMB
        showMenuBar = fresh.showMenuBar
        menuBarShowsFreeSpace = fresh.menuBarShowsFreeSpace
        weeklySummary = fresh.weeklySummary
        schedule = fresh.schedule
        autoClean = fresh.autoClean
        lowSpaceWarning = fresh.lowSpaceWarning
        lowSpaceThresholdGB = fresh.lowSpaceThresholdGB
        checkForUpdates = fresh.checkForUpdates
        skippedVersion = fresh.skippedVersion
    }
}

extension Color {
    init?(hex: String) {
        let digits = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(.sRGB,
                  red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    var hexString: String {
        guard let rgb = NSColor(self).usingColorSpace(.sRGB) else { return "#5856D6" }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
