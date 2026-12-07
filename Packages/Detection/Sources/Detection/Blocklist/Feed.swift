import Foundation

/// A public phishing list the app keeps a local copy of. Downloading a list sends nothing
/// about the user: the URLs they visit are only ever checked against the local copy.
public struct Feed: Hashable, Sendable, Identifiable {
    public enum Format: Hashable, Sendable {
        /// One URL per line; `#` starts a comment.
        case urlLines
        /// One domain per line; `#` starts a comment.
        case domainLines
    }

    public let id: String
    public let name: String
    public let url: URL
    public let format: Format
    /// The minimum time between downloads, to respect each source's limits.
    public let minimumInterval: TimeInterval
    /// Where the terms of use are, for `datasets/README.md` and the About window.
    public let termsURL: URL

    public init(id: String, name: String, url: URL, format: Format, minimumInterval: TimeInterval, termsURL: URL) {
        self.id = id
        self.name = name
        self.url = url
        self.format = format
        self.minimumInterval = minimumInterval
        self.termsURL = termsURL
    }
}

extension Feed {
    /// Community feed, updated every few hours. Terms: free for non-commercial use.
    public static let openPhish = Feed(
        id: "openphish", name: "OpenPhish",
        url: URL(string: "https://openphish.com/feed.txt")!, format: .urlLines,
        minimumInterval: 6 * 3600, termsURL: URL(string: "https://openphish.com/terms.html")!
    )

    /// abuse.ch URLhaus, URLs currently online. CC0. Asks clients not to poll more than every 5 minutes.
    public static let urlhaus = Feed(
        id: "urlhaus", name: "URLhaus",
        url: URL(string: "https://urlhaus.abuse.ch/downloads/text_online/")!, format: .urlLines,
        minimumInterval: 6 * 3600, termsURL: URL(string: "https://urlhaus.abuse.ch/api/#tos")!
    )

    /// Phishing.Database (mitchellkrogza), active phishing domains. MIT license, served by GitHub.
    public static let phishingDatabase = Feed(
        id: "phishing-database", name: "Phishing.Database",
        url: URL(string: "https://raw.githubusercontent.com/Phishing-Database/Phishing.Database/master/phishing-domains-ACTIVE.txt")!,
        format: .domainLines,
        minimumInterval: 6 * 3600, termsURL: URL(string: "https://github.com/Phishing-Database/Phishing.Database")!
    )

    /// PhishTank needs an account and an application key to download, so it's left out.
    public static let all: [Feed] = [.openPhish, .urlhaus, .phishingDatabase]
}

/// What a feed's text turned into.
public struct FeedEntries: Equatable, Sendable {
    /// Full URLs, as the feed lists them (already trimmed, comments removed).
    public var urls: [String]
    /// Bare hostnames, lowercased.
    public var domains: [String]

    public init(urls: [String] = [], domains: [String] = []) {
        self.urls = urls
        self.domains = domains
    }

    public var count: Int { urls.count + domains.count }
}

public enum FeedParser {
    /// Lenient: skips blank lines, comments and anything that isn't a URL or hostname.
    /// Caps the number of entries so a broken or hostile response can't eat the RAM.
    public static func parse(_ data: Data, format: Feed.Format, maxEntries: Int = 2_000_000) -> FeedEntries {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return FeedEntries() }
        var entries = FeedEntries()
        var seen = Set<String>()
        for raw in text.split(whereSeparator: \.isNewline) {
            guard entries.count < maxEntries else { break }
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix("!") else { continue }
            switch format {
            case .urlLines:
                guard let url = URL(string: line), let scheme = url.scheme?.lowercased(),
                      scheme == "http" || scheme == "https", url.host() != nil,
                      seen.insert(line).inserted
                else { continue }
                entries.urls.append(line)
            case .domainLines:
                // Some lists use hosts-file syntax: "0.0.0.0 example.com".
                let host = (line.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? line).lowercased()
                guard isHostname(host), seen.insert(host).inserted else { continue }
                entries.domains.append(host)
            }
        }
        return entries
    }

    static func isHostname(_ text: String) -> Bool {
        guard text.count <= 253, text.contains("."), !text.hasPrefix("."), !text.hasSuffix(".") else { return false }
        return text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." }
    }
}
