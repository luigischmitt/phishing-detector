import Foundation

/// Answers "is this URL on a phishing list?" from memory, in microseconds.
///
/// Two `Set`s: normalized full URLs (lowercased scheme and host, no fragment, no trailing
/// slash) and hostnames. A URL matches when its normalized form is listed, or when its
/// host or any parent domain down to the registrable domain is listed. Parents stop at
/// the registrable domain so a listed `evil.github.io` never flags all of `github.io`.
///
/// Issue #17 asked to measure this against SQLite. Both answer in microseconds, far under
/// the 1 ms goal, and an indexed SQLite table was even a little faster per probe. The sets
/// were kept because they need no database file, schema or C API, rebuild from the feeds
/// in a fraction of a second, and stay inside the RAM budget. Numbers: `docs/blocklist-metrics.md`.
public struct BlocklistIndex: Sendable {
    /// Which feed listed an entry, for the fish's explanation.
    public struct Match: Equatable, Sendable {
        public let feedName: String
        public let matchedOn: Kind

        public enum Kind: Equatable, Sendable {
            case url
            case domain(String)
        }
    }

    private var urls: [String: String] = [:]
    private var domains: [String: String] = [:]
    private let suffixes: PublicSuffixList

    public init(suffixes: PublicSuffixList = .shared) {
        self.suffixes = suffixes
    }

    public var urlCount: Int { urls.count }
    public var domainCount: Int { domains.count }
    public var isEmpty: Bool { urls.isEmpty && domains.isEmpty }

    /// Adds a feed's entries. Later feeds don't overwrite the name of an earlier match.
    public mutating func add(_ entries: FeedEntries, from feedName: String) {
        urls.reserveCapacity(urls.count + entries.urls.count)
        for raw in entries.urls {
            guard let key = Self.normalize(raw) else { continue }
            if urls[key] == nil { urls[key] = feedName }
        }
        domains.reserveCapacity(domains.count + entries.domains.count)
        for domain in entries.domains {
            let key = domain.lowercased()
            if domains[key] == nil { domains[key] = feedName }
        }
    }

    public func lookup(_ url: URL) -> Match? {
        if let key = Self.normalize(url.absoluteString), let feed = urls[key] {
            return Match(feedName: feed, matchedOn: .url)
        }
        guard !domains.isEmpty, var host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        if let feed = domains[host] { return Match(feedName: feed, matchedOn: .domain(host)) }

        // Parent domains, down to (and including) the registrable domain.
        let labels = host.split(separator: ".").map(String.init)
        guard let parts = suffixes.split(labels: labels) else { return nil }
        let registrableLength = parts.suffix.count + 1
        var length = labels.count - 1
        while length >= registrableLength {
            let parent = labels.suffix(length).joined(separator: ".")
            if let feed = domains[parent] { return Match(feedName: feed, matchedOn: .domain(parent)) }
            length -= 1
        }
        return nil
    }

    /// `HTTPS://Evil.Example/Path/#frag` → `https://evil.example/Path`. Paths and queries
    /// keep their case: servers treat them as case-sensitive.
    public static func normalize(_ raw: String) -> String? {
        guard var components = URLComponents(string: raw.trimmingCharacters(in: .whitespaces)),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host?.lowercased(), !host.isEmpty
        else { return nil }
        components.scheme = scheme
        components.host = host.hasSuffix(".") ? String(host.dropLast()) : host
        components.fragment = nil
        if (scheme == "https" && components.port == 443) || (scheme == "http" && components.port == 80) { components.port = nil }
        guard var text = components.string else { return nil }
        while text.hasSuffix("/") { text.removeLast() }
        return text
    }

    /// A rough figure for the RAM the index holds (keys, values and hash table overhead).
    public var estimatedBytes: Int {
        let keyBytes = urls.keys.reduce(0) { $0 + $1.utf8.count } + domains.keys.reduce(0) { $0 + $1.utf8.count }
        // ~16 bytes of String storage per key and per value, ~2× table slack.
        let overhead = (urls.count + domains.count) * (16 + 16) * 2
        return keyBytes + overhead
    }
}

extension FeedUpdater {
    /// Builds an index from the local copies. Empty when nothing was downloaded yet.
    public func buildIndex() -> BlocklistIndex {
        var index = BlocklistIndex()
        for feed in feeds {
            index.add(entries(of: feed), from: feed.name)
        }
        return index
    }
}
