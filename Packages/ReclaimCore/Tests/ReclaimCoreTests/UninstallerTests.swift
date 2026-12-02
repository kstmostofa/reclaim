import Foundation
import Testing
@testable import ReclaimCore

@Suite struct UninstallerTests {
    func makeApp(_ fx: Fixture, _ relative: String, id: String, name: String? = nil) throws {
        var info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": "2.1", "CFBundlePackageType": "APPL"]
        if let name { info["CFBundleDisplayName"] = name }
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        let plist = try fx.file(relative + "/Contents/Info.plist")
        try data.write(to: URL(fileURLWithPath: plist))
        try fx.file(relative + "/Contents/MacOS/app", size: 50_000)
    }

    @Test func listsAppsButNotApplesOrExcluded() throws {
        let fx = try Fixture()
        let home = fx.path("home")
        try makeApp(fx, "home/Applications/Tool.app", id: "com.example.Tool")
        try makeApp(fx, "home/Applications/Suite/Editor.app", id: "com.example.Editor", name: "Fancy Editor")
        try makeApp(fx, "home/Applications/Mail.app", id: "com.apple.mail")
        try makeApp(fx, "home/Applications/Reclaim.app", id: "io.github.kstmostofa.reclaim")
        let apps = AppUninstaller.installedApps(home: home, excluding: ["io.github.kstmostofa.reclaim"])
            .filter { $0.path.hasPrefix(home) }
        #expect(apps.map(\.name) == ["Fancy Editor", "Tool"])
        #expect(apps.first?.version == "2.1")
        #expect(apps.allSatisfy { !$0.isFromAppStore })
    }

    @Test func findsTheAppsFilesAndNothingElse() throws {
        let fx = try Fixture()
        let home = fx.path("home")
        let lib = "home/Library/"
        try makeApp(fx, "home/Applications/Tool.app", id: "com.example.Tool")
        // Its own files.
        try fx.file(lib + "Application Support/com.example.Tool/db", size: 5_000)
        try fx.file(lib + "Application Support/Tool/state", size: 2_000)
        try fx.file(lib + "Caches/com.example.Tool/c", size: 3_000)
        try fx.file(lib + "Preferences/com.example.Tool.plist")
        try fx.file(lib + "Preferences/ByHost/com.example.Tool.0A1B2C3D-1111.plist")
        try fx.file(lib + "Containers/com.example.Tool.ShareExtension/x")
        try fx.file(lib + "Group Containers/ABCDE12345.com.example.Tool/x")
        try fx.file(lib + "Saved Application State/com.example.Tool.savedState/w")
        try fx.file(lib + "HTTPStorages/com.example.Tool.binarycookies")
        try fx.file(lib + "LaunchAgents/com.example.Tool.updater.plist")
        // Not its files: a different app whose identifier starts the same, a separately installed helper app,
        // and another app's preferences.
        try fx.file(lib + "Application Support/com.example.ToolBox/x")
        try fx.file(lib + "Caches/com.example.Tool.Helper/x")
        try fx.file(lib + "Preferences/com.example.Other.plist")

        let app = try #require(AppUninstaller.app(at: fx.path("home/Applications/Tool.app")))
        let files = AppUninstaller.files(of: app, home: home, otherApps: ["com.example.Tool.Helper", "com.example"])
        let found = Set(files.map { String($0.path.dropFirst(home.count + 1)) })
        #expect(found == [
            "Applications/Tool.app",
            "Library/Application Support/com.example.Tool", "Library/Application Support/Tool",
            "Library/Caches/com.example.Tool", "Library/Preferences/com.example.Tool.plist",
            "Library/Preferences/ByHost/com.example.Tool.0A1B2C3D-1111.plist",
            "Library/Containers/com.example.Tool.ShareExtension", "Library/Group Containers/ABCDE12345.com.example.Tool",
            "Library/Saved Application State/com.example.Tool.savedState",
            "Library/HTTPStorages/com.example.Tool.binarycookies", "Library/LaunchAgents/com.example.Tool.updater.plist",
        ])
        #expect(files.first?.kind == .app)
        #expect(files.first { $0.path.hasSuffix("Application Support/Tool") }?.matchedByName == true)
        #expect(files.first { $0.kind == .caches }!.size >= 3_000)
    }

    @Test func unsafeNamesAreIgnored() throws {
        let fx = try Fixture()
        let home = fx.path("home")
        try makeApp(fx, "home/Applications/Evil.app", id: "com.example.Evil", name: "../../Documents")
        try fx.file("home/Documents/precious.txt")
        let app = try #require(AppUninstaller.app(at: fx.path("home/Applications/Evil.app")))
        let files = AppUninstaller.files(of: app, home: home)
        #expect(files.map(\.path) == [fx.path("home/Applications/Evil.app")])
    }
}
