import Foundation
import Testing
@testable import ReclaimCore

@Suite struct ProjectTests {
    @Test func groupsByRepositoryOrFolder() async throws {
        let fx = try Fixture()
        let old = Date().addingTimeInterval(-400 * 86_400)
        // A monorepo: two packages with their own node_modules, one repo.
        try fx.file("code/mono/.git/logs/HEAD", modified: old)
        try fx.file("code/mono/packages/web/package.json")
        try fx.file("code/mono/packages/web/node_modules/a/index.js", size: 4_000)
        try fx.file("code/mono/packages/web/.next/x", size: 2_000)
        try fx.file("code/mono/packages/api/package.json")
        try fx.file("code/mono/packages/api/node_modules/b/index.js", size: 3_000)
        // A project without git.
        try fx.file("code/sketch/Cargo.toml")
        try fx.file("code/sketch/target/debug/app", size: 9_000)
        // Tooling in the home folder's Library is not a project.
        try fx.file("home/Library/Developer/Xcode/DerivedData/App-1/x")

        let result = try await DiskScanner.fixture(home: fx.path("home")).scan(root: fx.root)
        let projects = ProjectGrouper.projects(from: result.suggestions(), tree: result.root, home: fx.path("home"))

        #expect(Set(projects.map(\.name)) == ["mono", "sketch"])
        #expect(projects.first!.size >= projects.last!.size)
        let mono = try #require(projects.first { $0.name == "mono" })
        #expect(mono.path == fx.path("code/mono"))
        #expect(Set(mono.items.map(\.match.ruleID)) == ["deps.nodeModules", "build.next"])
        #expect(mono.items.count == 3)
        #expect(mono.isGitRepository)
        #expect(abs(mono.lastCommit!.timeIntervalSince(old)) < 2)
        #expect(mono.size(atMost: .safe) < mono.size)

        let sketch = try #require(projects.first { $0.name == "sketch" })
        #expect(sketch.path == fx.path("code/sketch"))
        #expect(!sketch.isGitRepository)
        #expect(sketch.items.map(\.match.ruleID) == ["build.rustTarget"])
    }
}
