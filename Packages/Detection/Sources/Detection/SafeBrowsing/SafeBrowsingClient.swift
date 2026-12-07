import CryptoKit
import Foundation

/// Google Safe Browsing v5, local-list mode, for people who opt in with their own API key.
///
/// The `se-4b` list (social engineering) is downloaded as 4-byte hash prefixes and kept
/// locally. A URL is hashed on the Mac; only when one of its prefixes is on the local list
/// is that **4-byte prefix** (never the URL) sent to `hashes:search` to get the full hashes.
/// Any error means "not flagged": Safe Browsing only ever adds to what the app already knows.
public actor SafeBrowsingClient {
    public struct Settings: Equatable, Sendable {
        public var isEnabled: Bool
        public var apiKey: String

        public init(isEnabled: Bool = false, apiKey: String = "") {
            self.isEnabled = isEnabled
            self.apiKey = apiKey
        }

        /// Off by default, and off without a key.
        public var isActive: Bool { isEnabled && !apiKey.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    public enum Verdict: Equatable, Sendable {
        case notFlagged
        case flagged(threat: String)
    }

    public static let listName = "se-4b"
    static let base = URL(string: "https://safebrowsing.googleapis.com/v5/")!

    private let http: any HTTPFetching
    private let now: @Sendable () -> Date
    public private(set) var settings: Settings

    private var prefixes: [UInt32] = [] // sorted
    private var version: String?
    private var nextUpdate: Date = .distantPast
    /// Full hash → expiry, from `hashes:search` answers.
    private var cache: [Data: (threat: String?, expires: Date)] = [:]

    public init(settings: Settings, http: any HTTPFetching, now: @escaping @Sendable () -> Date = { Date() }) {
        self.settings = settings
        self.http = http
        self.now = now
    }

    public func update(settings: Settings) {
        if settings.apiKey != self.settings.apiKey {
            prefixes = []
            version = nil
            nextUpdate = .distantPast
            cache = [:]
        }
        self.settings = settings
    }

    public var prefixCount: Int { prefixes.count }

    // MARK: - List updates

    /// Fetches the list if it's due (server-set minimum wait). No-op when inactive.
    public func refreshList() async throws {
        guard settings.isActive, now() >= nextUpdate else { return }
        var components = URLComponents(url: Self.base.appending(path: "hashList/\(Self.listName)"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "key", value: settings.apiKey)]
        if let version { items.append(URLQueryItem(name: "version", value: version)) }
        components.queryItems = items
        let list = try await get(components.url!, as: HashListResponse.self)

        var updated = list.partialUpdate == true ? prefixes : []
        if let removals = list.compressedRemovals {
            let indices = Set(try removals.decode().map(Int.init))
            updated = updated.enumerated().filter { !indices.contains($0.offset) }.map(\.element)
        }
        if let additions = list.additionsFourBytes {
            updated.append(contentsOf: try additions.decode())
        }
        updated.sort()

        if let expected = list.sha256Checksum.flatMap({ Data(base64Encoded: $0) }), Self.checksum(updated) != expected {
            // Out of sync: drop everything and start over on the next refresh.
            prefixes = []
            version = nil
            nextUpdate = now()
            throw ClientError.checksumMismatch
        }
        prefixes = updated
        version = list.version
        nextUpdate = now().addingTimeInterval(Self.seconds(list.minimumWaitDuration) ?? 1800)
    }

    // MARK: - Lookups

    public func check(_ url: URL) async -> Verdict {
        guard settings.isActive, !prefixes.isEmpty else { return .notFlagged }
        let hashes = SafeBrowsingExpressions.hashPrefixes(for: url.absoluteString)
        let time = now()

        var unknown: [UInt32] = []
        for hash in hashes {
            if let cached = cache[hash.fullHash], cached.expires > time {
                if let threat = cached.threat { return .flagged(threat: threat) }
                continue
            }
            if Self.contains(prefixes, hash.prefix) { unknown.append(hash.prefix) }
        }
        guard !unknown.isEmpty else { return .notFlagged }

        guard let answer = try? await searchHashes(Array(Set(unknown))) else { return .notFlagged }
        let expires = time.addingTimeInterval(Self.seconds(answer.cacheDuration) ?? 300)
        var found: String?
        let byHash = Dictionary((answer.fullHashes ?? []).compactMap { full -> (Data, String)? in
            guard let data = Data(base64Encoded: full.fullHash) else { return nil }
            return (data, full.fullHashDetails?.first?.threatType ?? "SOCIAL_ENGINEERING")
        }, uniquingKeysWith: { first, _ in first })
        for hash in hashes where unknown.contains(hash.prefix) {
            let threat = byHash[hash.fullHash]
            cache[hash.fullHash] = (threat, expires)
            if found == nil, let threat { found = threat }
        }
        return found.map { .flagged(threat: $0) } ?? .notFlagged
    }

    /// Sends only 4-byte prefixes, base64, as `hashPrefixes`.
    private func searchHashes(_ prefixes: [UInt32]) async throws -> SearchHashesResponse {
        var components = URLComponents(url: Self.base.appending(path: "hashes:search"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "key", value: settings.apiKey)] + prefixes.map {
            URLQueryItem(name: "hashPrefixes", value: Self.bytes($0).base64EncodedString())
        }
        return try await get(components.url!, as: SearchHashesResponse.self)
    }

    // MARK: - HTTP

    enum ClientError: Error {
        case status(Int)
        case checksumMismatch
    }

    private func get<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(FeedUpdater.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await http.fetch(request)
        guard response.statusCode == 200 else { throw ClientError.status(response.statusCode) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - Helpers

    static func bytes(_ prefix: UInt32) -> Data {
        Data([UInt8(prefix >> 24), UInt8((prefix >> 16) & 0xFF), UInt8((prefix >> 8) & 0xFF), UInt8(prefix & 0xFF)])
    }

    /// SHA-256 over the sorted prefixes as big-endian bytes, as the server computes it.
    static func checksum(_ sorted: [UInt32]) -> Data {
        var hasher = SHA256()
        for prefix in sorted { hasher.update(data: bytes(prefix)) }
        return Data(hasher.finalize())
    }

    static func contains(_ sorted: [UInt32], _ value: UInt32) -> Bool {
        var low = 0, high = sorted.count
        while low < high {
            let mid = (low + high) / 2
            if sorted[mid] < value { low = mid + 1 } else { high = mid }
        }
        return low < sorted.count && sorted[low] == value
    }

    /// `"3.5s"` → 3.5
    static func seconds(_ duration: String?) -> TimeInterval? {
        guard let duration, duration.hasSuffix("s") else { return nil }
        return TimeInterval(duration.dropLast())
    }
}

// MARK: - Wire format (JSON representation of the v5 protos)

struct RiceDelta32: Decodable {
    var firstValue: UInt32?
    var riceParameter: Int?
    var entriesCount: Int?
    var encodedData: String?

    func decode() throws -> [UInt32] {
        try RiceDecoder.decode(
            firstValue: firstValue ?? 0, riceParameter: riceParameter ?? 0, entriesCount: entriesCount ?? 0,
            encoded: encodedData.flatMap { Data(base64Encoded: $0) } ?? Data()
        )
    }
}

struct HashListResponse: Decodable {
    var name: String?
    var version: String?
    var partialUpdate: Bool?
    var compressedRemovals: RiceDelta32?
    var minimumWaitDuration: String?
    var sha256Checksum: String?
    var additionsFourBytes: RiceDelta32?
}

struct SearchHashesResponse: Decodable {
    struct FullHash: Decodable {
        struct Detail: Decodable {
            var threatType: String?
        }
        var fullHash: String
        var fullHashDetails: [Detail]?
    }
    var fullHashes: [FullHash]?
    var cacheDuration: String?
}

/// Turning a Safe Browsing match into the app's risk terms.
public enum SafeBrowsingVerdict {
    public static func assessment(adding heuristics: RiskAssessment, url: URL) -> RiskAssessment {
        let reason = Reason(signal: .blocklisted, message: "Google Safe Browsing lists this address as a scam site.")
        return HeuristicEngine.assessment(
            from: [reason] + heuristics.reasons,
            registrableDomain: heuristics.registrableDomain ?? HeuristicEngine.default.siteKey(for: url)
        )
    }
}
