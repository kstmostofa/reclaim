import Foundation
import Testing
@testable import ReclaimCore

@Suite struct UpdateTests {
    @Test func versionsCompare() {
        #expect(AppVersion("1.1.0")! > AppVersion("1.0.0")!)
        #expect(AppVersion("v1.10")! > AppVersion("1.9.9")!)
        #expect(AppVersion("1.0")! == AppVersion("1.0.0")!)
        #expect(AppVersion("2.0.0-beta.1")! == AppVersion("2.0.0")!)
        #expect(AppVersion("") == nil)
        #expect(AppVersion("one.two") == nil)
        #expect(AppVersion("1..2") == nil)
    }

    @Test func parsesGitHubRelease() throws {
        let json = """
        {"tag_name": "v1.1.0", "body": "## New\\n- History", "html_url": "https://github.com/o/r/releases/tag/v1.1.0",
         "published_at": "2026-12-01T10:00:00Z", "draft": false,
         "assets": [{"name": "Reclaim.zip", "browser_download_url": "https://example.com/Reclaim.zip"},
                    {"name": "Reclaim.dmg", "browser_download_url": "https://example.com/Reclaim.dmg"}]}
        """
        let release = try UpdateChecker.parse(Data(json.utf8))
        #expect(release.version == "1.1.0")
        #expect(release.notes == "## New\n- History")
        #expect(release.downloadURL?.absoluteString == "https://example.com/Reclaim.dmg")
        #expect(release.publishedAt != nil)
        #expect(release.isNewer(than: "1.0.0"))
        #expect(!release.isNewer(than: "1.1.0"))
        #expect(!release.isNewer(than: "1.2"))
    }

    @Test func releaseWithoutAssetsOrNotes() throws {
        let json = #"{"tag_name": "1.2.0", "html_url": "https://github.com/o/r/releases/tag/1.2.0"}"#
        let release = try UpdateChecker.parse(Data(json.utf8))
        #expect(release.version == "1.2.0")
        #expect(release.notes.isEmpty)
        #expect(release.downloadURL == nil)
    }

    @Test func versionFromReleasePage() {
        let page = URL(string: "https://github.com/o/r/releases/tag/v1.1.0")!
        let release = UpdateChecker.release(fromPage: page, repo: "o/r")
        #expect(release?.version == "1.1.0")
        #expect(release?.downloadURL?.absoluteString == "https://github.com/o/r/releases/download/v1.1.0/Reclaim.dmg")
        #expect(UpdateChecker.release(fromPage: URL(string: "https://github.com/o/r/releases")!, repo: "o/r") == nil)
    }
}
