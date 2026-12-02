import ReclaimCore
import SwiftUI

@main
struct ReclaimApp: App {
    @State private var settings: AppSettings
    @State private var model: AppModel

    init() {
        let settings = AppSettings()
        _settings = State(initialValue: settings)
        let model = AppModel(settings: settings)
        _model = State(initialValue: model)
        model.startBackgroundWork()
    }

    var body: some Scene {
        Window("Reclaim", id: "main") {
            ContentView()
                .environment(model)
                .environment(settings)
                .tint(settings.accentColor)
                .frame(minWidth: 980, minHeight: 560)
                .onAppear { settings.applyAppearance() }
        }
        .defaultSize(width: 1200, height: 760)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { model.checkForUpdates(userInitiated: true) }
            }
            CommandGroup(after: .newItem) {
                Button("Scan") { model.startScan() }
                    .keyboardShortcut("r")
                    .disabled(model.phase == .scanning)
                Button("Full Scan") { model.startScan(full: true) }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(model.phase == .scanning)
            }
        }

        MenuBarExtra(isInserted: Binding(get: { settings.showMenuBar }, set: { settings.showMenuBar = $0 })) {
            MenuBarView()
                .environment(model)
                .environment(settings)
                .tint(settings.accentColor)
        } label: {
            MenuBarLabel()
                .environment(model)
                .environment(settings)
        }
        .menuBarExtraStyle(.window)

        // The menu-bar window's content in an ordinary window, opened by `-previewMenuBar YES` for screenshots.
        Window("Menu Bar Preview", id: "menubar-preview") {
            MenuBarView()
                .environment(model)
                .environment(settings)
                .tint(settings.accentColor)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environment(model)
                .environment(settings)
                .tint(settings.accentColor)
        }
    }
}

enum SidebarItem: Hashable {
    case overview
    case category(SuggestionCategory)
    case diskMap
    case projects
    case largeFiles
    case duplicates
    case containers
    case simulators
    case apps
    case system
    case history
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    /// `-section duplicates` (or diskMap, largeFiles) opens that screen at launch; used for screenshots.
    @State private var selection: SidebarItem? = ContentView.launchSection()
    @AppStorage("showInspector") private var showInspector = true
    /// The one-time notice about permanent deletion and Full Disk Access.
    @AppStorage("welcomeShown") private var welcomeShown = false
    @State private var showWelcome = false
    /// Asks people who saw the welcome screen before update checks existed, once.
    @State private var showUpdatePrompt = false

    /// The inspector belongs to the suggestion lists. It is a column of the window rather than of the detail
    /// view, because an inspector inside a split view's detail pushes the whole window sideways as it opens.
    private var inspectorShown: Binding<Bool> {
        Binding(
            get: {
                switch selection {
                case .category, .largeFiles: showInspector
                default: false
                }
            },
            set: { showInspector = $0 }
        )
    }
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    private static func launchSection() -> SidebarItem {
        let section = UserDefaults.standard.string(forKey: "section") ?? ""
        // `-section category:buildCache` opens a suggestion category.
        if section.hasPrefix("category:"), let category = SuggestionCategory(rawValue: String(section.dropFirst(9))) {
            return .category(category)
        }
        return switch section {
        case "diskMap": .diskMap
        case "projects": .projects
        case "largeFiles": .largeFiles
        case "duplicates": .duplicates
        case "containers": .containers
        case "simulators": .simulators
        case "apps": .apps
        case "system": .system
        case "history": .history
        default: .overview
        }
    }

    @ViewBuilder private var detailColumn: some View {
        VStack(spacing: 0) {
            switch selection {
            case .category(let category):
                ItemListView(title: category.title, items: model.suggestions(in: category))
                    .id(category)
            case .largeFiles:
                ItemListView(title: "Large Files", items: model.largeFiles,
                             emptyMessage: "No files of \(settings.largeFileThresholdMB) MB or more outside the suggestions.")
            case .diskMap:
                DiskMapView()
            case .projects:
                ProjectsView()
            case .duplicates:
                DuplicatesView()
            case .containers:
                ContainersView()
            case .simulators:
                SimulatorsView()
            case .apps:
                AppsView()
            case .system:
                SystemView(selection: $selection)
            case .history:
                HistoryView()
            case .overview, nil:
                OverviewView(selection: $selection)
            }
            if !model.ticked.isEmpty {
                ActionBar()
            }
        }
        // The deletion toast floats over the content, above the action bar.
        .overlay(alignment: .bottomTrailing) {
            DeletionToast()
                .padding(.trailing, 20)
                .padding(.bottom, model.ticked.isEmpty ? 20 : 64)
                .animation(.smooth, value: model.deletion?.report == nil)
        }
    }

    var body: some View {
        NavigationSplitView {
            Sidebar(selection: $selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } detail: {
            detailColumn
        }
        .inspector(isPresented: inspectorShown) {
            InspectorView(item: model.inspected)
                .inspectorColumnWidth(min: 240, ideal: 280, max: 400)
        }
        .sheet(isPresented: $showWelcome, onDismiss: {
            welcomeShown = true
            settings.updatePromptShown = true
        }) {
            WelcomeView()
                .environment(model)
                .environment(settings)
                .tint(settings.accentColor)
        }
        .onAppear {
            // Opened from the menu bar at a particular screen.
            if let section = model.requestedSection {
                selection = section
                model.requestedSection = nil
            }
            // Screenshot launches pass -autoScan or -section and skip the notice.
            let scripted = UserDefaults.standard.bool(forKey: "autoScan") || UserDefaults.standard.string(forKey: "section") != nil
                || UserDefaults.standard.string(forKey: "demoDeletion") != nil
            if !welcomeShown && !scripted { showWelcome = true }
            if welcomeShown && !settings.updatePromptShown && !scripted { showUpdatePrompt = true }
        }
        .alert("Check for updates automatically?", isPresented: $showUpdatePrompt) {
            Button("Check Weekly") {
                settings.checkForUpdates = true
                settings.updatePromptShown = true
                model.checkForUpdates(userInitiated: false)
            }
            Button("Not Now", role: .cancel) { settings.updatePromptShown = true }
        } message: {
            Text("Once a week Reclaim asks GitHub whether there is a newer release. Nothing about you or your disk is sent. You can change this in Settings › General.")
        }
        .sheet(isPresented: Binding(get: { model.showUpdateSheet }, set: { model.showUpdateSheet = $0 })) {
            UpdateSheet()
                .environment(model)
                .tint(settings.accentColor)
        }
        .sheet(isPresented: Binding(get: { model.showDeletionDetails }, set: { model.showDeletionDetails = $0 })) {
            DeletionDetails()
                .environment(model)
                .tint(settings.accentColor)
        }
        .task {
            // `-autoScan YES` on the command line starts a scan at launch; used for screenshots.
            if UserDefaults.standard.bool(forKey: "autoScan") && model.phase == .idle { model.startScan() }
            // `-helperSelfTest <path>` asks the installed helper to delete that path and /etc/hosts, and logs the
            // answers; used to check a real install without clicking through the app.
            if let target = UserDefaults.standard.string(forKey: "helperSelfTest") {
                let status = await model.helper.status()
                FileHandle.standardError.write(Data("helper status: \(status)\n".utf8))
                let results = (try? await model.helper.remove(paths: [target, "/etc/hosts"])) ?? [:]
                FileHandle.standardError.write(Data("helper results: \(results)\n".utf8))
            }
            if UserDefaults.standard.bool(forKey: "previewMenuBar") { openWindow(id: "menubar-preview") }
            // `-demoDeletion ok` (or `fail`) deletes a throwaway folder made in the temporary directory, to show
            // the deletion toast without touching anything real; `fail` adds a path that does not exist.
            if let demo = UserDefaults.standard.string(forKey: "demoDeletion") {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ReclaimDemo-\(UUID().uuidString)")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for i in 0..<40 { try? Data(count: 3_000_000).write(to: folder.appendingPathComponent("file\(i).bin")) }
                var items = [DeletionItem(path: folder.path, size: 120_000_000, title: "Demo folder")]
                if demo == "fail" { items.append(DeletionItem(path: folder.path + "-missing", size: 1, title: "Missing")) }
                try? await Task.sleep(for: .seconds(1))
                model.delete(items)
            }
            // `-demoUninstall <app path>` uninstalls that app and its files without asking, to test the uninstaller
            // on a throwaway app.
            if let path = UserDefaults.standard.string(forKey: "demoUninstall"), let app = model.addApp(at: path) {
                await model.uninstall(app, files: await model.files(of: app))
            }
            // `-checkUpdatesNow YES` runs an update check at launch and shows its sheet.
            if UserDefaults.standard.bool(forKey: "checkUpdatesNow") { model.checkForUpdates(userInitiated: true) }
            // `-openSettings YES` opens Settings at launch, for the same reason.
            if UserDefaults.standard.bool(forKey: "openSettings") { openSettings() }
        }
        .onChange(of: settings.largeFileThresholdMB) { model.recomputeLargeFiles() }
        .onChange(of: model.requestedSection) {
            if let section = model.requestedSection {
                selection = section
                model.requestedSection = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshAccess()
            model.refreshRunningApps()
        }
        .onChange(of: model.phase) {
            // `-autoDuplicates YES` searches for duplicates as soon as a scan finishes, for screenshots.
            if model.phase == .scanned && UserDefaults.standard.bool(forKey: "autoDuplicates") { model.findDuplicates() }
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Label("Overview", systemImage: "internaldrive")
                .tag(SidebarItem.overview)
            Section("Suggestions") {
                if model.categories.isEmpty {
                    Text(model.phase == .scanning ? "Scanning…" : "Scan to see suggestions")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.categories, id: \.category) { entry in
                    Label(entry.category.title, systemImage: entry.category.systemImage)
                        .badge(Text(Format.size(entry.size)).monospacedDigit())
                        .tag(SidebarItem.category(entry.category))
                }
            }
            Section("Explore") {
                Label("Disk Map", systemImage: "chart.bar.doc.horizontal")
                    .tag(SidebarItem.diskMap)
                Label("Projects", systemImage: "folder.badge.gearshape")
                    .badge(model.projects.isEmpty ? nil : Text(Format.size(model.projects.reduce(0) { $0 + $1.size })).monospacedDigit())
                    .tag(SidebarItem.projects)
                Label("Large Files", systemImage: SuggestionCategory.largeFiles.systemImage)
                    .badge(model.largeFiles.isEmpty ? nil : Text(Format.size(model.total(of: model.largeFiles))).monospacedDigit())
                    .tag(SidebarItem.largeFiles)
                Label("Duplicates", systemImage: SuggestionCategory.duplicates.systemImage)
                    .badge(model.duplicates.map { Text(Format.size($0.reduce(0) { $0 + $1.reclaimable })).monospacedDigit() })
                    .tag(SidebarItem.duplicates)
                Label("Containers", systemImage: SuggestionCategory.containers.systemImage)
                    .badge(model.dockerItems.isEmpty ? nil : Text(Format.size(model.dockerItems.reduce(0) { $0 + $1.size })).monospacedDigit())
                    .tag(SidebarItem.containers)
                Label("Simulators", systemImage: "iphone.gen3")
                    .badge((model.simulatorItems ?? []).isEmpty ? nil
                           : Text(Format.size((model.simulatorItems ?? []).reduce(0) { $0 + $1.size })).monospacedDigit())
                    .tag(SidebarItem.simulators)
                Label("Apps", systemImage: "square.grid.2x2")
                    .tag(SidebarItem.apps)
                Label("System", systemImage: "lock.shield")
                    .badge(model.helperStatus == .needsPairing ? Text("!") : nil)
                    .tag(SidebarItem.system)
            }
            Section("Activity") {
                Label("History", systemImage: "clock.arrow.circlepath")
                    .tag(SidebarItem.history)
            }
        }
        .safeAreaInset(edge: .bottom) { UpdateNotice() }
    }
}
