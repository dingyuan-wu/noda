import Foundation

/// Lightweight semantic version parser and comparator (e.g. `0.1.1` vs `v0.1.2`).
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int, patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(_ raw: String) {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^[vV]"#, with: "", options: .regularExpression)
            .split(separator: "-", maxSplits: 1)
            .first
            .map(String.init) ?? ""
        let parts = cleaned.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty else { return nil }
        self.major = parts[0]
        self.minor = parts.count > 1 ? parts[1] : 0
        self.patch = parts.count > 2 ? parts[2] : 0
    }

    public var description: String { "\(major).\(minor).\(patch)" }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public enum UpdateCheckResult: Sendable, Equatable {
    case upToDate(currentVersion: String)
    case updateAvailable(latestVersion: String, releaseURL: URL, releaseNotes: String)
    case failed(String)
}

/// Checks GitHub Releases API for newer versions of Noda (no telemetry, on-demand only).
public enum UpdateChecker {
    public static let defaultRepo = "woodti/noda"
    public static let brewUpgradeCommand = "brew update && brew upgrade --cask woodti/tap/noda"

    public static func currentBundleVersion() -> String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.1"
    }

    public static func evaluate(
        currentVersion: String,
        latestTag: String,
        releaseURL: URL,
        releaseNotes: String = ""
    ) -> UpdateCheckResult {
        guard let current = AppVersion(currentVersion), let latest = AppVersion(latestTag) else {
            return .failed("版本号解析失败（当前 \(currentVersion)，远端 \(latestTag)）")
        }
        if latest > current {
            return .updateAvailable(
                latestVersion: latest.description,
                releaseURL: releaseURL,
                releaseNotes: releaseNotes
            )
        }
        return .upToDate(currentVersion: current.description)
    }

    public static func checkLatestRelease(
        currentVersion: String = currentBundleVersion(),
        repo: String = defaultRepo
    ) async -> UpdateCheckResult {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            return .failed("无效的检查更新地址")
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Noda/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        struct GitHubRelease: Decodable {
            let tag_name: String
            let html_url: String
            let body: String?
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed("未收到有效 HTTP 响应")
            }
            guard (200...299).contains(http.statusCode) else {
                if http.statusCode == 403 {
                    return .failed("GitHub API 请求频率受限，请稍后再试")
                }
                return .failed("检查更新失败（HTTP \(http.statusCode)）")
            }
            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            let fallbackURL = URL(string: "https://github.com/\(repo)/releases/latest")!
            let targetURL = URL(string: release.html_url) ?? fallbackURL
            return evaluate(
                currentVersion: currentVersion,
                latestTag: release.tag_name,
                releaseURL: targetURL,
                releaseNotes: release.body ?? ""
            )
        } catch {
            return .failed("网络请求失败：\(error.localizedDescription)")
        }
    }
}
