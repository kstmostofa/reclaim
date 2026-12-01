import Foundation

/// Per-app caches and logs in the user's Library.
public enum AppCacheRules {
    public static func all(home: String) -> [any Rule] {
        [
            LocationRule(
                id: "app.caches", title: "App cache", path: home + "/Library/Caches", matchChildren: true,
                category: .appCache, level: .safe,
                reason: "Data an app keeps to work faster.",
                consequence: "The app rebuilds it; it may start slower once. Quit the app first if it is running."
            ),
            LocationRule(
                id: "app.gradleDaemon", title: "Gradle daemon logs", path: home + "/.gradle/daemon",
                category: .logs, level: .safe,
                reason: "Logs and registry files written by Gradle's background daemon.",
                consequence: "Nothing is lost; Gradle recreates the folder on the next build."
            ),
            LocationRule(
                id: "app.logs", title: "Logs", path: home + "/Library/Logs", matchChildren: true,
                category: .logs, level: .safe,
                reason: "Log and crash-report files written by apps.",
                consequence: "Nothing is lost except the old logs themselves."
            ),
        ] + editorCaches(home: home)
    }

    /// Caches inside VS Code and the editors built on it, which keep them in Application Support.
    static func editorCaches(home: String) -> [any Rule] {
        let editors = [("Code", "VS Code"), ("Cursor", "Cursor"), ("Windsurf", "Windsurf"), ("VSCodium", "VSCodium")]
        let folders = ["Cache", "CachedData", "CachedExtensionVSIXs", "Code Cache", "GPUCache"]
        return editors.flatMap { folder, name in
            folders.map { cache in
                LocationRule(
                    id: "app.editorCache", title: "\(name) cache", path: "\(home)/Library/Application Support/\(folder)/\(cache)",
                    category: .appCache, level: .safe,
                    reason: "Data \(name) keeps to start and load extensions faster. Settings and extensions are elsewhere.",
                    consequence: "Rebuilt by \(name); it may start slower once. Quit it first if it is running."
                )
            }
        }
    }
}
