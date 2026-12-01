import Foundation

/// A version such as `1.2.0` or `v1.2`, compared part by part; missing parts count as zero.
public struct AppVersion: Sendable, Comparable, CustomStringConvertible {
    public let parts: [Int]

    public init?(_ string: String) {
        var text = string.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        // Anything after a hyphen or plus, such as -beta.1, is ignored.
        text = String(text.prefix { $0 != "-" && $0 != "+" })
        let parts = text.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.parts = parts.map { $0! }
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        for i in 0..<max(lhs.parts.count, rhs.parts.count) {
            let a = i < lhs.parts.count ? lhs.parts[i] : 0
            let b = i < rhs.parts.count ? rhs.parts[i] : 0
            if a != b { return a < b }
        }
        return false
    }

    public static func == (lhs: AppVersion, rhs: AppVersion) -> Bool { !(lhs < rhs) && !(rhs < lhs) }
}

/// The latest published release.
public struct ReleaseInfo: Sendable, Equatable {
    public var version: String
    public var notes: String
    public var pageURL: URL
    /// The disk image, when the release has one.
    public var downloadURL: URL?
    public var publishedAt: Date?

    public init(version: String, notes: String, pageURL: URL, downloadURL: URL?, publishedAt: Date?) {
        self.version = version
        self.notes = notes
        self.pageURL = pageURL
        self.downloadURL = downloadURL
        self.publishedAt = publishedAt
    }

    /// True when this release is newer than `current`. Unreadable versions are never newer.
    public func isNewer(than current: String) -> Bool {
        guard let mine = AppVersion(current), let theirs = AppVersion(version) else { return false }
        return theirs > mine
    }
}

/// Asks GitHub for the latest release. Sends nothing but the request itself: no identifiers, cookies or cache.
public struct UpdateChecker: Sendable {
    public var repo: String
    public var latestReleaseURL: URL { URL(string: "https://api.github.com/repos/\(repo)/releases/latest")! }
    /// Redirects to the latest release's page; used when the API's hourly limit for this network is used up.
    public var latestReleasePageURL: URL { URL(string: "https://github.com/\(repo)/releases/latest")! }

    public init(repo: String = "kstmostofa/reclaim") {
        self.repo = repo
    }

    public enum CheckError: LocalizedError {
        case badResponse(Int)

        public var errorDescription: String? {
            switch self {
            case .badResponse(let status): "GitHub answered with status \(status)."
            }
        }
    }

    public func latest() async throws -> ReleaseInfo {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // GitHub requires a user agent; this one names only the app.
        request.setValue("Reclaim", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 403 || status == 429 {
            return try await fromReleasePage(session: session)
        }
        guard status == 200 else { throw CheckError.badResponse(status) }
        return try Self.parse(data)
    }

    /// The version alone, read from where github.com/…/releases/latest redirects. No notes, but no rate limit.
    private func fromReleasePage(session: URLSession) async throws -> ReleaseInfo {
        var request = URLRequest(url: latestReleasePageURL)
        request.httpMethod = "HEAD"
        request.setValue("Reclaim", forHTTPHeaderField: "User-Agent")
        let (_, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let page = response.url, let release = Self.release(fromPage: page, repo: repo) else {
            throw CheckError.badResponse(status)
        }
        return release
    }

    /// Reads a release page URL such as https://github.com/o/r/releases/tag/v1.1.0.
    static func release(fromPage page: URL, repo: String) -> ReleaseInfo? {
        let parts = page.pathComponents
        guard parts.count >= 2, parts[parts.count - 2] == "tag" else { return nil }
        let tag = parts[parts.count - 1]
        var version = tag
        if version.hasPrefix("v") || version.hasPrefix("V") { version.removeFirst() }
        guard AppVersion(version) != nil else { return nil }
        return ReleaseInfo(version: version, notes: "", pageURL: page,
                           downloadURL: URL(string: "https://github.com/\(repo)/releases/download/\(tag)/Reclaim.dmg"),
                           publishedAt: nil)
    }

    /// Reads GitHub's release JSON.
    public static func parse(_ data: Data) throws -> ReleaseInfo {
        struct Asset: Decodable {
            var name: String
            var browser_download_url: URL
        }
        struct Release: Decodable {
            var tag_name: String
            var body: String?
            var html_url: URL
            var published_at: Date?
            var assets: [Asset]?
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let release = try decoder.decode(Release.self, from: data)
        let dmg = release.assets?.first { $0.name.lowercased().hasSuffix(".dmg") }
        var version = release.tag_name
        if version.hasPrefix("v") || version.hasPrefix("V") { version.removeFirst() }
        return ReleaseInfo(version: version, notes: release.body ?? "", pageURL: release.html_url,
                           downloadURL: dmg?.browser_download_url, publishedAt: release.published_at)
    }
}
