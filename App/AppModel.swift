import AppKit
import Observation
import os
import SwiftUI
import ReclaimCore

/// The app's state: the last scan, what is ticked, and any deletion in progress.
@MainActor @Observable
final class AppModel {
    enum Phase: Equatable {
        case idle
        case scanning
        case scanned
    }

    struct DeletionRun {
        var total: Int
        var done = 0
        var current = ""
        var report: DeletionReport?
    }

    let settings: AppSettings
    private(set) var phase = Phase.idle
    private(set) var progress = ScanProgress.Snapshot()
    private(set) var volume = VolumeInfo.forPath()
    private(set) var result: ScanResult?
    /// The scanned tree, kept up to date as things are deleted.
    private(set) var tree: FileNode?
    private(set) var suggestions: [Suggestion] = [] {
        didSet { recomputeProjects() }
    }
    /// Project folders and their build output and dependencies, from the current suggestions.
    private(set) var projects: [Project] = []
    private(set) var largeFiles: [Suggestion] = []
    private(set) var scanError: String?
    /// Nil until duplicates are searched for after the current scan.
    private(set) var duplicates: [DuplicateGroup]?
    private(set) var isFindingDuplicates = false
    /// Nil until Docker has been checked.
    private(set) var dockerStatus: DockerClient.Status?
    private(set) var dockerItems: [DockerItem] = []
    private(set) var isLoadingDocker = false
    private(set) var dockerError: String?
    /// Nil until Simulators have been checked.
    private(set) var simulatorItems: [SimulatorItem]?
    private(set) var isLoadingSimulators = false
    private(set) var simulatorError: String?
    /// Installed apps for the uninstaller; nil until the Apps screen first opens.
    private(set) var apps: [InstalledApp]?
    /// Each app's size, filled in as they are measured.
    private(set) var appSizes: [String: Int64] = [:]
    private(set) var isLoadingApps = false
    /// Nil until checked.
    private(set) var helperStatus: HelperManager.Status?
    private(set) var helperError: String?
    /// Local Time Machine snapshot dates, oldest first.
    private(set) var snapshots: [String] = []
    private(set) var duplicateProgress = DuplicateProgress.Snapshot()
    private(set) var runningBundleIDs: Set<String> = []
    private(set) var hasFullDiskAccess = PrivacyAccess.hasFullDiskAccess()
    /// True when the last scan left out folders macOS would have asked about.
    private(set) var lastScanSkippedPrivateFolders = false
    /// Paths ticked for deletion.
    var ticked: Set<String> = []
    /// The suggestion shown in the inspector.
    var inspected: Suggestion?
    /// When the last scan finished and what it found, kept across launches for the menu bar and schedule.
    private(set) var lastScanDate = UserDefaults.standard.object(forKey: "lastScanDate") as? Date
    private(set) var lastReclaimable = (UserDefaults.standard.object(forKey: "lastReclaimable") as? NSNumber)?.int64Value
    var deletion: DeletionRun?
    /// Every deletion run, newest first; loaded when the History screen first opens.
    private(set) var historyRuns: [DeletionReport]?
    /// Shows what a deletion could not remove.
    var showDeletionDetails = false
    /// A screen the menu bar asked the main window to show.
    var requestedSection: SidebarItem?

    /// What each tickable path is, whichever screen it was ticked on.
    @ObservationIgnored private var tickable: [String: DeletionItem] = [:]
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var duplicateTask: Task<Void, Never>?
    @ObservationIgnored private let history = HistoryLog()
    @ObservationIgnored private let protectedPaths = ProtectedPaths()
    @ObservationIgnored private let docker = DockerClient()
    @ObservationIgnored private let simulators = SimulatorClient()
    @ObservationIgnored let helper = HelperManager()
    @ObservationIgnored private let scheduler = ScanScheduler()
    @ObservationIgnored private var lowSpace = LowSpaceAlert(threshold: 0)
    @ObservationIgnored private var monitorTask: Task<Void, Never>?
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    /// `-spaceLogPath <file>` reads and writes another log; used for screenshots with sample data.
    /// Watches the scanned folder from the start of each full scan, for rescans of changes only.
    @ObservationIgnored private let changeTracker = ChangeTracker()
    @ObservationIgnored private var lastFullScan: Date?
    @ObservationIgnored private var lastScanConfiguration: ScanConfiguration?
    /// True when the last scan only looked at folders that changed since the one before.
    private(set) var lastScanWasIncremental = false
    @ObservationIgnored private let spaceLog = SpaceLog(
        fileURL: UserDefaults.standard.string(forKey: "spaceLogPath").map { URL(fileURLWithPath: $0) } ?? SpaceLog.defaultURL)
    @ObservationIgnored private var lastSpaceSample: Date?
    /// Free space over time, oldest first; loaded when the Overview first shows the chart.
    private(set) var spaceSamples: [SpaceSample]?
    @ObservationIgnored private let updater = UpdateChecker()

    enum UpdateState: Equatable {
        case idle
        case checking
        case upToDate
        case available(ReleaseInfo)
        case failed(String)
    }

    private(set) var updateState = UpdateState.idle
    private(set) var lastUpdateCheck = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
    /// The update sheet: what a check found, or that it is still checking.
    var showUpdateSheet = false

    init(settings: AppSettings) {
        self.settings = settings
    }

    // MARK: Scanning

    /// What a scan depends on besides the files themselves. A rescan of changes only is valid while it is the same.
    private struct ScanConfiguration: Equatable, Codable {
        var root: String
        var excluded: Set<String>
        var customRules: [CustomRule]
        var downloadsAgeDays: Int

        /// The same in every launch: sets are written in a fixed order.
        func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            try container.encode(root)
            try container.encode(excluded.sorted())
            try container.encode(customRules)
            try container.encode(downloadsAgeDays)
        }
    }

    /// A rescan of changes only is trusted for a day; after that a full scan catches what file events can't show,
    /// such as downloads growing old and apps being uninstalled.
    static let fullScanInterval: TimeInterval = 24 * 3600

    /// Scans the disk. When nothing that rules depend on has changed since a full scan less than a day ago, only the
    /// folders that changed since are scanned again; `full` forces a complete scan.
    @discardableResult
    func startScan(full: Bool = false) -> Task<Void, Never>? {
        guard phase != .scanning else { return scanTask }
        scanTask?.cancel()
        phase = .scanning
        scanError = nil
        progress = ScanProgress.Snapshot()
        let tracker = ScanProgress()
        var options = ScanOptions()
        options.excludedPaths = Set(settings.excludedFolders)
        refreshAccess()
        // Without Full Disk Access these folders raise consent dialogs that stall the scan until answered.
        let skipPrivate = !hasFullDiskAccess
        options.excludedPaths.formUnion(skipPrivate ? PrivacyAccess.promptingLocations()
                                                    : PrivacyAccess.alwaysPromptingLocations())
        let scanner = DiskScanner(rules: .defaults(custom: settings.customRules, downloadsAgeDays: settings.downloadsAgeDays),
                                  options: options)
        let root = settings.scanScope.root
        let configuration = ScanConfiguration(root: root, excluded: options.excludedPaths, customRules: settings.customRules,
                                              downloadsAgeDays: settings.downloadsAgeDays)
        // Rescan changes only when the last full scan is recent, made the same way, and the watcher kept up.
        var previous: ScanResult?
        var changedFolders: Set<String> = []
        if !full, let result, let tree, configuration == lastScanConfiguration, changeTracker.watchedPath == root,
           let lastFull = lastFullScan, Date().timeIntervalSince(lastFull) < Self.fullScanInterval {
            changeTracker.flush()
            let changes = changeTracker.take()
            if !changes.needsFullScan {
                previous = ScanResult(root: tree, startedAt: result.startedAt, duration: result.duration,
                                      unreadableFolders: result.unreadableFolders)
                changedFolders = changes.folders
            }
        }
        // The first scan after launch starts from the scan saved last time, when it is still good.
        let restore = !full && result == nil && previous == nil && !UserDefaults.standard.bool(forKey: "noSavedScan")
        if previous == nil && !restore { changeTracker.start(watching: root) }
        var fullScanDate = lastFullScan
        scanTask = Task {
            let poller = Task {
                while !Task.isCancelled {
                    progress = tracker.snapshot
                    try? await Task.sleep(for: .milliseconds(120))
                }
            }
            defer { poller.cancel() }
            if restore, let restored = await restoreSavedScan(root: root, configuration: configuration) {
                previous = restored.snapshot.result
                changedFolders = restored.changes
                fullScanDate = restored.snapshot.info.lastFullScan
            }
            let incremental = previous != nil
            let base = previous
            let changed = changedFolders
            do {
                let scan = try await Task.detached(priority: .userInitiated) {
                    if let base {
                        try await scanner.rescan(base, changedFolders: changed, progress: tracker)
                    } else {
                        try await scanner.scan(root: root, progress: tracker)
                    }
                }.value
                progress = tracker.snapshot
                lastScanSkippedPrivateFolders = skipPrivate
                lastScanWasIncremental = incremental
                lastScanConfiguration = configuration
                lastFullScan = incremental ? fullScanDate : scan.startedAt
                Self.log.notice("Scan of \(root, privacy: .private) took \(scan.duration, format: .fixed(precision: 2)) s, \(incremental ? "changes only (\(changed.count) folders)" : "full", privacy: .public)")
                apply(scan)
                saveScan(scan, configuration: configuration)
            } catch is CancellationError {
                // Changes collected for this scan are gone, so the next one must be a full scan.
                lastFullScan = nil
                phase = result == nil ? .idle : .scanned
            } catch {
                lastFullScan = nil
                scanError = error.localizedDescription
                phase = result == nil ? .idle : .scanned
            }
        }
        return scanTask
    }

    func cancelScan() {
        scanTask?.cancel()
    }

    // MARK: Saved scan

    static let log = Logger(subsystem: "io.github.kstmostofa.reclaim", category: "scan")

    /// The last scan, kept so the first scan after launch only looks at what changed while Reclaim wasn't running.
    static let savedScanURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "io.github.kstmostofa.reclaim")
        .appendingPathComponent("last-scan.bin")

    /// What a saved scan must match besides the files: the same folder, exclusions and rules, and the same app build,
    /// since rules change between versions.
    private static func fingerprint(_ configuration: ScanConfiguration) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = (try? encoder.encode(configuration)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "\(currentVersion) (\(build)) \(json)"
    }

    /// Loads the saved scan and replays what changed on disk since it, when the scan is from a full scan under a day
    /// old, made the same way, and macOS still has every change since. Otherwise starts watching from now for a full
    /// scan and returns nil.
    private func restoreSavedScan(root: String, configuration: ScanConfiguration)
        async -> (snapshot: ScanSnapshot, changes: Set<String>)? {
        let url = Self.savedScanURL
        let snapshot = await Task.detached(priority: .userInitiated) { try? ScanSnapshot.read(from: url) }.value
        let reason: String
        if let snapshot {
            if snapshot.root.path != root || snapshot.info.configuration != Self.fingerprint(configuration) {
                reason = "settings or app version changed"
            } else if Date().timeIntervalSince(snapshot.info.lastFullScan) >= Self.fullScanInterval {
                reason = "last full scan over a day ago"
            } else if snapshot.info.eventDatabase != ScanSnapshot.eventDatabase(for: root) {
                reason = "file event database changed"
            } else {
                changeTracker.start(watching: root, since: snapshot.info.eventID)
                if await changeTracker.waitForHistory(timeout: .seconds(20)) {
                    changeTracker.flush()
                    let changes = changeTracker.take()
                    if !changes.needsFullScan { return (snapshot, changes.folders) }
                    reason = "macOS can't list every change since"
                } else {
                    reason = "changes since took too long to replay"
                }
            }
        } else {
            reason = "no saved scan"
        }
        Self.log.notice("Saved scan not used: \(reason, privacy: .public)")
        changeTracker.start(watching: root)
        return nil
    }

    /// Saves the scan in the background, with the newest change it already reflects.
    private func saveScan(_ scan: ScanResult, configuration: ScanConfiguration) {
        guard let lastFullScan, let database = ScanSnapshot.eventDatabase(for: scan.root.path) else { return }
        let info = ScanSnapshot.Info(startedAt: scan.startedAt, duration: scan.duration,
                                     unreadableFolders: scan.unreadableFolders, lastFullScan: lastFullScan,
                                     eventID: changeTracker.consumedThrough, eventDatabase: database,
                                     configuration: Self.fingerprint(configuration))
        let snapshot = ScanSnapshot(info: info, root: scan.root)
        let url = Self.savedScanURL
        Task.detached(priority: .utility) { try? snapshot.write(to: url) }
    }

    private func apply(_ scan: ScanResult) {
        duplicateTask?.cancel()
        duplicates = nil
        result = scan
        tree = scan.root
        suggestions = scan.suggestions().filter { !isHidden($0) }
        tickable = [:]
        for s in suggestions { tickable[s.path] = s.deletionItem }
        recomputeLargeFiles()
        // Items that need the helper are only ticked for you when the helper can actually delete them.
        let helperReady = helperStatus == .ready
        ticked = settings.preselectSafe
            ? Set(suggestions.filter { $0.level.isPreselected && ($0.isDeletableByUser || helperReady) }.map(\.path))
            : []
        refreshRunningApps()
        volume = VolumeInfo.forPath()
        phase = .scanned
        lastScanDate = Date()
        lastReclaimable = reclaimable
        UserDefaults.standard.set(lastScanDate, forKey: "lastScanDate")
        UserDefaults.standard.set(reclaimable, forKey: "lastReclaimable")
        recordSpace(reclaimable: reclaimable)
        refreshDocker()
        refreshSimulators()
        refreshHelper(measure: true)
    }

    /// Rebuilds Large Files from the tree, for example after the threshold changes.
    func recomputeLargeFiles() {
        guard let result, let tree else { return }
        largeFiles = ScanResult(root: tree, startedAt: result.startedAt, duration: result.duration,
                                unreadableFolders: result.unreadableFolders)
            .largeFiles(threshold: settings.largeFileThreshold)
            .filter { !isHidden($0) }
        for s in largeFiles { tickable[s.path] = s.deletionItem }
    }

    // MARK: Space over time

    func loadSpaceSamples() {
        let spaceLog = spaceLog
        Task {
            spaceSamples = await Task.detached(priority: .userInitiated) { spaceLog.load() }.value
        }
    }

    /// Records free space at most once an hour, and always right after a scan, with what it found.
    private func recordSpace(reclaimable: Int64? = nil) {
        guard let volume else { return }
        let now = Date()
        if reclaimable == nil, let last = lastSpaceSample, now.timeIntervalSince(last) < 3600 { return }
        let sample = SpaceSample(date: now, free: volume.available, total: volume.total, reclaimable: reclaimable)
        try? spaceLog.append(sample)
        lastSpaceSample = now
        spaceSamples?.append(sample)
    }

    // MARK: Projects

    private func recomputeProjects() {
        guard let tree else {
            projects = []
            return
        }
        projects = ProjectGrouper.projects(from: suggestions, tree: tree)
    }

    // MARK: Hiding

    /// True for a suggestion the user asked never to see again, by its path or its rule.
    func isHidden(_ suggestion: Suggestion) -> Bool {
        HiddenSuggestions(paths: settings.hiddenPaths, ruleIDs: settings.hiddenRules.keys).contains(suggestion)
    }

    /// Never suggests these paths again, and takes them out of every list now.
    func hide(paths: Set<String>) {
        settings.hiddenPaths += paths.filter { !settings.hiddenPaths.contains($0) }.sorted()
        removeHidden()
    }

    /// Never suggests anything this built-in rule finds again.
    func hide(rule match: RuleMatch) {
        settings.hiddenRules[match.ruleID] = match.title
        removeHidden()
    }

    /// Whether "Never Suggest Any …" makes sense for this suggestion: built-in rules only, since the user can
    /// turn their own rules off, and not Large Files, which is a size rather than a rule.
    func canHideRule(of suggestion: Suggestion) -> Bool {
        suggestion.match.category != .largeFiles && !suggestion.match.ruleID.hasPrefix("custom.")
    }

    private func removeHidden() {
        let hidden = Set((suggestions + largeFiles).filter(isHidden).map(\.path))
        suggestions.removeAll { hidden.contains($0.path) }
        largeFiles.removeAll { hidden.contains($0.path) }
        ticked.subtract(hidden)
        if let inspected, hidden.contains(inspected.path) { self.inspected = nil }
    }

    // MARK: Background work

    /// Starts scheduled scans and the low-space check. They run while the app runs, menu bar or not.
    func startBackgroundWork() {
        let spaceLog = spaceLog
        Task {
            let last = await Task.detached(priority: .utility) {
                try? spaceLog.compact()
                return spaceLog.load().last?.date
            }.value
            lastSpaceSample = max(lastSpaceSample ?? .distantPast, last ?? .distantPast)
        }
        scheduler.start(
            schedule: { await MainActor.run { self.settings.schedule } },
            lastRun: { await MainActor.run { self.lastScanDate } },
            onDue: { await self.runScheduledScan() }
        )
        monitorTask = Task {
            while !Task.isCancelled {
                checkFreeSpace()
                sendWeeklySummaryIfDue()
                // Every minute, so free space in the menu bar stays current; the space log is written hourly.
                try? await Task.sleep(for: .seconds(60))
            }
        }
        updateTask = Task {
            while !Task.isCancelled {
                if settings.checkForUpdates && Date().timeIntervalSince(lastUpdateCheck ?? .distantPast) > 7 * 24 * 3600 {
                    checkForUpdates(userInitiated: false)
                }
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    // MARK: Updates

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    var availableUpdate: ReleaseInfo? {
        if case .available(let release) = updateState { release } else { nil }
    }

    /// Asks GitHub for the latest release. A check the user started opens the update sheet whatever it finds;
    /// a scheduled one stays quiet unless there is a version the user hasn't skipped.
    func checkForUpdates(userInitiated: Bool) {
        if userInitiated { showUpdateSheet = true }
        guard updateState != .checking else { return }
        let previous = updateState
        updateState = .checking
        let updater = updater
        Task {
            do {
                let release = try await updater.latest()
                lastUpdateCheck = Date()
                UserDefaults.standard.set(lastUpdateCheck, forKey: "lastUpdateCheck")
                if release.isNewer(than: Self.currentVersion) && (userInitiated || release.version != settings.skippedVersion) {
                    updateState = .available(release)
                    if !userInitiated {
                        Notifier.post(title: "Reclaim \(release.version) is available",
                                      body: "Open Reclaim to see what's new and download it.")
                    }
                } else {
                    updateState = .upToDate
                }
            } catch {
                // A failed scheduled check keeps what was known before and tries again in an hour.
                updateState = userInitiated ? .failed(error.localizedDescription) : previous
            }
        }
    }

    func skip(_ release: ReleaseInfo) {
        settings.skippedVersion = release.version
        updateState = .upToDate
        showUpdateSheet = false
    }

    /// A scan started by the schedule. By default it only notifies; with auto-clean on, it deletes Safe items
    /// nothing has touched for 24 hours.
    func runScheduledScan() async {
        guard phase != .scanning, deletion == nil else { return }
        await startScan()?.value
        guard phase == .scanned else { return }
        if settings.autoClean {
            let items = AutoCleanPolicy().items(from: suggestions)
            if !items.isEmpty {
                let report = await runDeletion(items.map(\.deletionItem))
                Notifier.post(title: "Reclaim freed \(Format.size(report.freedBytes))",
                              body: "Scheduled clean-up deleted \(report.outcomes.count - report.failures.count) Safe items untouched for a day.")
                return
            }
        }
        guard reclaimable > 0 else { return }
        Notifier.post(title: "\(Format.size(reclaimable)) can be reclaimed",
                      body: "\(Format.size(safeReclaimable)) of it is Safe to delete. Open Reclaim to review.")
    }

    /// Every Safe item Reclaim can delete right now, for the menu bar's Clean button.
    var cleanableSafeItems: [Suggestion] {
        suggestions.filter { $0.level == .safe && ($0.isDeletableByUser || helperStatus == .ready) }
    }

    func cleanSafeItems() async {
        let items = cleanableSafeItems
        guard !items.isEmpty, deletion == nil else { return }
        let report = await runDeletion(items.map(\.deletionItem))
        Notifier.post(title: "Reclaim freed \(Format.size(report.freedBytes))",
                      body: report.failures.isEmpty ? "Deleted \(report.outcomes.count) Safe items."
                                                    : "\(report.failures.count) items could not be deleted. Open Reclaim for details.")
    }

    /// True when free space is below the low-space threshold and the warning is on.
    var isLowOnSpace: Bool {
        guard settings.lowSpaceWarning, let volume else { return false }
        return volume.available < Int64(settings.lowSpaceThresholdGB) * 1_000_000_000
    }

    /// How free space changed over the last 7 days, once the space log is loaded.
    var weekChange: SpaceChange? {
        spaceSamples.flatMap { SpaceChange.over(7 * 24 * 3600, in: $0) }
    }

    /// Once a week, when turned on: how free space changed and what the last scan found.
    func sendWeeklySummaryIfDue() {
        guard settings.weeklySummary else { return }
        let key = "lastWeeklySummary"
        let now = Date()
        guard let last = UserDefaults.standard.object(forKey: key) as? Date else {
            // The first summary comes a week after turning it on, when there is a week to sum up.
            UserDefaults.standard.set(now, forKey: key)
            return
        }
        guard now.timeIntervalSince(last) >= 7 * 24 * 3600 else { return }
        UserDefaults.standard.set(now, forKey: key)
        let spaceLog = spaceLog
        let reclaimable = lastReclaimable
        Task {
            let samples = await Task.detached(priority: .utility) { spaceLog.load() }.value
            let change = SpaceChange.over(7 * 24 * 3600, in: samples)
            var lines: [String] = []
            if let change {
                lines.append(change.freed >= 0
                             ? "Free space grew by \(Format.size(change.freed)) this week, to \(Format.size(change.to.free))."
                             : "\(Format.size(-change.freed)) of free space was used this week; \(Format.size(change.to.free)) is left.")
            }
            if let reclaimable, reclaimable > 0 {
                lines.append("The last scan found \(Format.size(reclaimable)) you could reclaim.")
            }
            guard !lines.isEmpty else { return }
            Notifier.post(title: "Your week in storage", body: lines.joined(separator: " "))
        }
    }

    func checkFreeSpace() {
        volume = VolumeInfo.forPath()
        recordSpace()
        guard settings.lowSpaceWarning, let volume else { return }
        lowSpace.threshold = Int64(settings.lowSpaceThresholdGB) * 1_000_000_000
        if lowSpace.shouldWarn(available: volume.available) {
            Notifier.post(title: "Only \(Format.size(volume.available)) free on \(volume.name)",
                          body: lastReclaimable.map { "The last scan found \(Format.size($0)) you could reclaim." }
                              ?? "Scan with Reclaim to see what you can delete.")
        }
    }

    // MARK: Helper

    /// Checks the helper and lists local snapshots. With `measure`, also asks the helper for the true size of
    /// suggestions the scan could not fully read because they belong to root.
    func refreshHelper(measure: Bool = false) {
        Task {
            helperStatus = await helper.status()
            snapshots = await LocalSnapshots.dates()
            for date in snapshots {
                let path = LocalSnapshots.path(for: date)
                tickable[path] = DeletionItem(path: path, size: 0, title: "Time Machine snapshot \(date)",
                                              category: .system, level: .safe)
            }
            ticked = ticked.filter { LocalSnapshots.date(of: $0).map(snapshots.contains) ?? true }
            if measure && helperStatus == .ready { await measureRootOwned() }
        }
    }

    private func measureRootOwned() async {
        let paths = suggestions.filter { !$0.isDeletableByUser }.map(\.path)
        guard !paths.isEmpty, let sizes = try? await helper.measure(paths: paths) else { return }
        suggestions = suggestions.map { s in
            guard let size = sizes[s.path], size > s.size else { return s }
            tickable[s.path] = DeletionItem(path: s.path, size: size, title: s.match.title, category: s.category, level: s.level)
            return Suggestion(path: s.path, name: s.name, isDirectory: s.isDirectory, size: size, modified: s.modified,
                              match: s.match, isDeletableByUser: false)
        }
        .sorted { $0.size > $1.size }
    }

    /// Installs or re-pairs the helper. macOS asks for the password in its own dialog.
    func installHelper() {
        helperError = nil
        do {
            try helper.install()
        } catch HelperManager.InstallError.cancelled {
        } catch {
            helperError = error.localizedDescription
        }
        refreshHelper(measure: true)
    }

    func uninstallHelper() {
        helperError = nil
        do {
            try helper.uninstall()
        } catch HelperManager.InstallError.cancelled {
        } catch {
            helperError = error.localizedDescription
        }
        refreshHelper()
    }

    // MARK: Docker

    /// Checks the Docker engine and lists what it can remove. Newly found Safe items are ticked when
    /// Safe items are ticked after scans.
    func refreshDocker() {
        guard !isLoadingDocker else { return }
        isLoadingDocker = true
        dockerError = nil
        let docker = docker
        Task {
            defer { isLoadingDocker = false }
            let status = await docker.status()
            dockerStatus = status
            guard case .running = status else {
                dockerItems = []
                return
            }
            do {
                let items = try await docker.removableItems()
                let known = Set(dockerItems.map(\.path))
                for item in items { tickable[item.path] = item.deletionItem }
                if settings.preselectSafe {
                    ticked.formUnion(items.filter { $0.level == .safe && !known.contains($0.path) }.map(\.path))
                }
                let current = Set(items.map(\.path))
                ticked = ticked.filter { !$0.hasPrefix("docker:") || current.contains($0) }
                dockerItems = items
            } catch {
                dockerError = error.localizedDescription
            }
        }
    }

    // MARK: Simulators

    /// Lists Simulator runtimes and unavailable simulators. Newly found Safe items are ticked when Safe items
    /// are ticked after scans.
    func refreshSimulators() {
        guard !isLoadingSimulators else { return }
        isLoadingSimulators = true
        simulatorError = nil
        let simulators = simulators
        Task {
            defer { isLoadingSimulators = false }
            do {
                let items = try await simulators.items().filter { item in
                    !settings.hiddenPaths.contains(item.path)
                }
                let known = Set((simulatorItems ?? []).map(\.path))
                for item in items { tickable[item.path] = item.deletionItem }
                if settings.preselectSafe {
                    ticked.formUnion(items.filter { $0.level == .safe && !known.contains($0.path) }.map(\.path))
                }
                let current = Set(items.map(\.path))
                ticked = ticked.filter { !$0.hasPrefix("simulator:") || current.contains($0) }
                simulatorItems = items
            } catch {
                simulatorError = error.localizedDescription
                simulatorItems = []
            }
        }
    }

    // MARK: Duplicates

    func findDuplicates() {
        guard let tree, !isFindingDuplicates else { return }
        isFindingDuplicates = true
        duplicateProgress = DuplicateProgress.Snapshot()
        let tracker = DuplicateProgress()
        let finder = DuplicateFinder(minimumSize: Int64(settings.duplicateMinimumMB) * 1_000_000)
        duplicateTask = Task {
            let poller = Task {
                while !Task.isCancelled {
                    duplicateProgress = tracker.snapshot
                    try? await Task.sleep(for: .milliseconds(120))
                }
            }
            defer {
                poller.cancel()
                isFindingDuplicates = false
            }
            guard let groups = try? await Task.detached(priority: .userInitiated, operation: {
                try await finder.find(in: tree, progress: tracker)
            }).value else { return }
            duplicateProgress = tracker.snapshot
            for group in groups {
                for file in group.files { tickable[file.path] = group.deletionItem(for: file) }
            }
            duplicates = groups
        }
    }

    func cancelDuplicates() {
        duplicateTask?.cancel()
    }

    /// Ticks every copy except the one `choice` keeps, in each of `groups`. Groups the choice does not
    /// apply to are left as they are.
    func keep(_ choice: KeepChoice, in groups: [DuplicateGroup]) {
        for group in groups {
            let delete = choice.copiesToDelete(in: group)
            guard !delete.isEmpty else { continue }
            ticked.subtract(group.files.map(\.path))
            ticked.formUnion(delete.map(\.path))
        }
    }

    // MARK: Queries

    func suggestions(in category: SuggestionCategory) -> [Suggestion] {
        suggestions.filter { $0.category == category }
    }

    func total(of items: some Sequence<Suggestion>) -> Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    /// Categories that have anything in them, largest first.
    var categories: [(category: SuggestionCategory, size: Int64, count: Int)] {
        Dictionary(grouping: suggestions, by: \.category)
            .map { ($0.key, total(of: $0.value), $0.value.count) }
            .sorted { $0.1 > $1.1 }
    }

    var reclaimable: Int64 { total(of: suggestions) }
    var safeReclaimable: Int64 { total(of: suggestions.filter { $0.level == .safe }) }

    /// Everything ticked, leaving out anything inside another ticked folder so nothing is counted twice.
    var tickedItems: [DeletionItem] {
        let items = ticked.compactMap { tickable[$0] }.sorted { $0.path < $1.path }
        var out: [DeletionItem] = []
        for item in items {
            if let last = out.last, item.path.hasPrefix(last.path + "/") { continue }
            out.append(item)
        }
        return out
    }

    var tickedSize: Int64 { tickedItems.reduce(0) { $0 + $1.size } }

    /// True when the item is an app's cache or data and that app is running now.
    func belongsToRunningApp(_ suggestion: Suggestion) -> Bool {
        suggestion.category == .appCache || suggestion.category == .appLeftovers
            ? runningBundleIDs.contains(suggestion.name.lowercased())
            : false
    }

    func refreshAccess() {
        hasFullDiskAccess = PrivacyAccess.hasFullDiskAccess()
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(PrivacyAccess.settingsURL)
    }

    func refreshRunningApps() {
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
    }

    func canDelete(_ path: String) -> Bool {
        !protectedPaths.isProtected(path)
    }

    // MARK: Selection

    func tickAllSafe(in items: [Suggestion]) {
        ticked.formUnion(items.filter { $0.level == .safe }.map(\.path))
    }

    func untick(_ items: [Suggestion]) {
        ticked.subtract(items.map(\.path))
    }

    func untickAll() {
        ticked.removeAll()
    }

    /// Ticks or unticks anything in the disk map.
    func setTicked(_ node: FileNode, _ on: Bool) {
        guard on else {
            ticked.remove(node.path)
            return
        }
        guard canDelete(node.path) else { return }
        if tickable[node.path] == nil {
            tickable[node.path] = DeletionItem(path: node.path, size: node.size, title: node.match?.title ?? node.name,
                                               category: node.match?.category, level: node.match?.level)
        }
        ticked.insert(node.path)
    }

    // MARK: Deleting

    /// Deletes every ticked item at once; no confirmation, by design.
    func deleteTicked() {
        delete(tickedItems)
    }

    /// Deletes `items` with the progress toast.
    func delete(_ items: [DeletionItem]) {
        guard !items.isEmpty, deletion == nil else { return }
        deletion = DeletionRun(total: items.count, current: items[0].path)
        Task { await runDeletion(items) }
    }

    /// Deletes `items`, sending each to Docker, the helper or the file deleter, then updates every list and
    /// the history. Progress shows in the deletion sheet when one is open.
    @discardableResult
    func runDeletion(_ items: [DeletionItem], prior: [DeletionOutcome] = []) async -> DeletionReport {
        let deleter = Deleter(mode: settings.moveToTrash ? .trash : .permanent)
        // Docker items are removed by Docker, snapshots by the helper; everything else is a file or folder.
        let dockerByPath = Dictionary(uniqueKeysWithValues: dockerItems.map { ($0.path, $0) })
        let dockerItems = items.compactMap { dockerByPath[$0.path] }
        let simulatorByPath = Dictionary(uniqueKeysWithValues: (simulatorItems ?? []).map { ($0.path, $0) })
        let simulatorItems = items.compactMap { simulatorByPath[$0.path] }
        let snapshotItems = items.filter { LocalSnapshots.date(of: $0.path) != nil }
        let files = items.filter {
            dockerByPath[$0.path] == nil && simulatorByPath[$0.path] == nil && LocalSnapshots.date(of: $0.path) == nil
        }
        let docker = docker
        let simulators = simulators
        let helper = helper
        let helperReady = helperStatus == .ready
        let permanent = !settings.moveToTrash
        let history = history
        var report = await Task.detached(priority: .userInitiated) {
            await deleter.delete(files) { done, outcome in
                Task { @MainActor in
                    self.deletion?.done = done
                    self.deletion?.current = outcome.item.path
                }
            }
        }.value
        // What the user may not delete goes to the helper, when it is installed and deletion is permanent.
        let denied = report.outcomes.indices.filter { report.outcomes[$0].error == Deleter.permissionDenied }
        if !denied.isEmpty {
            if helperReady && permanent {
                deletion?.current = "Asking the helper…"
                let paths = denied.map { report.outcomes[$0].item.path }
                let results = (try? await helper.remove(paths: paths)) ?? [:]
                for index in denied {
                    if let result = results[report.outcomes[index].item.path] {
                        report.outcomes[index].error = result.isEmpty ? nil : result
                    }
                }
            } else {
                for index in denied {
                    report.outcomes[index].error = helperReady
                        ? "Belongs to another user. Turn off Move to Trash to delete it with the helper."
                        : "Belongs to another user, such as root. Install the helper in System to delete it."
                }
            }
        }
        report.outcomes.insert(contentsOf: prior, at: 0)
        report.outcomes += await docker.remove(dockerItems) { outcome in
            Task { @MainActor in
                self.deletion?.done += 1
                self.deletion?.current = outcome.item.title
            }
        }
        report.outcomes += await simulators.remove(simulatorItems) { outcome in
            Task { @MainActor in
                self.deletion?.done += 1
                self.deletion?.current = outcome.item.title
            }
        }
        if !snapshotItems.isEmpty {
            let dates = snapshotItems.compactMap { LocalSnapshots.date(of: $0.path) }
            let results = helperReady ? ((try? await helper.deleteLocalSnapshots(dates: dates)) ?? [:]) : [:]
            for item in snapshotItems {
                let result = LocalSnapshots.date(of: item.path).flatMap { results[$0] }
                let error = helperReady ? (result.map { $0.isEmpty ? nil : $0 } ?? "The helper did not answer.")
                                        : "Deleting snapshots needs the helper."
                report.outcomes.append(DeletionOutcome(item: item, error: error))
            }
            deletion?.done += snapshotItems.count
        }
        report.finishedAt = Date()
        try? history.append(report)
        if historyRuns != nil { historyRuns?.insert(report, at: 0) }
        finish(report)
        if !dockerItems.isEmpty { refreshDocker() }
        if !simulatorItems.isEmpty { refreshSimulators() }
        if !snapshotItems.isEmpty { refreshHelper() }
        return report
    }

    // MARK: Uninstalling apps

    /// Lists installed apps, then measures them one by one in the background.
    func loadApps() {
        guard !isLoadingApps else { return }
        isLoadingApps = true
        let ownID = Bundle.main.bundleIdentifier ?? ""
        Task {
            let list = await Task.detached(priority: .userInitiated) {
                AppUninstaller.installedApps(excluding: [ownID])
            }.value
            apps = list
            isLoadingApps = false
            for app in list where appSizes[app.path] == nil {
                let path = app.path
                appSizes[path] = await Task.detached(priority: .utility) { SizeMeasurer.allocatedSize(of: path) }.value
            }
        }
    }

    /// Adds an app dropped onto the window to the list, if it is one and isn't there yet.
    func addApp(at path: String) -> InstalledApp? {
        guard let app = AppUninstaller.app(at: path) else { return nil }
        if apps?.contains(where: { $0.path == app.path }) != true {
            apps = (apps ?? []) + [app]
            Task {
                appSizes[path] = await Task.detached(priority: .utility) { SizeMeasurer.allocatedSize(of: path) }.value
            }
        }
        return app
    }

    /// The app and everything it keeps in the Library, measured.
    func files(of app: InstalledApp) async -> [AppFile] {
        let others = Set((apps ?? []).map(\.bundleID))
        return await Task.detached(priority: .userInitiated) { AppUninstaller.files(of: app, otherApps: others) }.value
    }

    func isRunning(_ app: InstalledApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
    }

    func quit(_ app: InstalledApp) {
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
    }

    /// Removes the app and the chosen files, the way any deletion runs, then drops the app from the list once
    /// it is gone.
    func uninstall(_ app: InstalledApp, files: [AppFile]) async {
        guard deletion == nil, !files.isEmpty else { return }
        var items = files.map { $0.deletionItem(appName: app.name) }
        deletion = DeletionRun(total: items.count, current: items[0].path)
        // An app installed by an installer or the App Store belongs to root. Finder moves those to the Trash
        // after asking for an administrator's password, and so does this; the helper never touches /Applications.
        var prior: [DeletionOutcome] = []
        if let index = items.firstIndex(where: { $0.path == app.path }),
           let owner = (try? FileManager.default.attributesOfItem(atPath: app.path))?[.ownerAccountID] as? NSNumber,
           owner.uint32Value != getuid() {
            let item = items.remove(at: index)
            do {
                _ = try await NSWorkspace.shared.recycle([URL(fileURLWithPath: app.path)])
                prior.append(DeletionOutcome(item: item, error: nil))
            } catch {
                prior.append(DeletionOutcome(item: item, error: error.localizedDescription))
            }
            deletion?.done = 1
        }
        await runDeletion(items, prior: prior)
        if !FileManager.default.fileExists(atPath: app.path) {
            apps?.removeAll { $0.path == app.path }
            appSizes[app.path] = nil
        }
    }

    // MARK: History

    var historyFileURL: URL { history.fileURL }

    func loadHistory() {
        let history = history
        Task {
            historyRuns = await Task.detached(priority: .userInitiated) { history.load() }.value
        }
    }

    func clearHistory() {
        try? history.clear()
        historyRuns = []
    }

    private func finish(_ report: DeletionReport) {
        // A file that failed but is no longer there is gone all the same; Docker items have no file to check.
        let gone = Set(report.outcomes.filter {
            $0.succeeded || ($0.item.path.hasPrefix("/") && !FileManager.default.fileExists(atPath: $0.item.path))
        }.map(\.item.path))
        func isGone(_ path: String) -> Bool {
            gone.contains(path) || gone.contains { path.hasPrefix($0 + "/") }
        }
        suggestions.removeAll { isGone($0.path) }
        largeFiles.removeAll { isGone($0.path) }
        duplicates = duplicates?.compactMap { group in
            let left = group.files.filter { !isGone($0.path) }
            return left.count > 1 ? DuplicateGroup(hash: group.hash, size: group.size, files: left) : nil
        }
        dockerItems.removeAll { gone.contains($0.path) }
        simulatorItems?.removeAll { gone.contains($0.path) }
        ticked = ticked.filter { !isGone($0) }
        tree = tree?.removing(gone)
        volume = VolumeInfo.forPath()
        deletion?.done = report.outcomes.count
        deletion?.report = report
        // A clean run's toast goes away by itself; one with failures waits for the user.
        if report.failures.isEmpty {
            let finished = report.finishedAt
            Task {
                try? await Task.sleep(for: .seconds(4))
                if deletion?.report?.finishedAt == finished && !showDeletionDetails { withAnimation(.smooth) { deletion = nil } }
            }
        }
    }

    func dismissDeletion() {
        withAnimation(.smooth) { deletion = nil }
    }

    // MARK: Finder

    func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }
}

enum Format {
    /// Formatters are safe to use from any thread once configured.
    nonisolated(unsafe) private static let sizeFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        // "0 KB", not "Zero KB".
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    static func size(_ bytes: Int64) -> String {
        sizeFormatter.string(fromByteCount: bytes)
    }

    static func count(_ n: Int) -> String {
        n.formatted(.number)
    }
}
