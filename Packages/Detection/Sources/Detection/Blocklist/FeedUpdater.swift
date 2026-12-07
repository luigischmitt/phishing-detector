import Foundation

/// The network, as far as the updater is concerned. Tests pass a fake; the app passes
/// `URLSession`. Nothing but feed URLs ever goes through it.
public protocol HTTPFetching: Sendable {
    func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension URLSession: HTTPFetching {
    public func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// What the updater remembers about one feed between runs.
public struct FeedState: Codable, Equatable, Sendable {
    public var lastChecked: Date?
    /// When the local copy last got new content.
    public var lastUpdated: Date?
    public var etag: String?
    public var lastModified: String?
    public var entryCount: Int
    public var lastError: String?

    public init(lastChecked: Date? = nil, lastUpdated: Date? = nil, etag: String? = nil, lastModified: String? = nil, entryCount: Int = 0, lastError: String? = nil) {
        self.lastChecked = lastChecked
        self.lastUpdated = lastUpdated
        self.etag = etag
        self.lastModified = lastModified
        self.entryCount = entryCount
        self.lastError = lastError
    }
}

/// Keeps a local copy of each feed in a folder: `<id>.txt` (the raw list as downloaded) and
/// `state.json`. Conditional requests (ETag / If-Modified-Since) avoid re-downloading an
/// unchanged list, a per-feed minimum interval respects each source's limits, and a failed
/// download keeps the last good copy.
public actor FeedUpdater {
    public enum Outcome: Equatable, Sendable {
        case updated(entries: Int)
        case notModified
        case skippedTooSoon
        case failed(String)
    }

    private let folder: URL
    private let http: any HTTPFetching
    private let feeds: [Feed]
    private let now: @Sendable () -> Date
    private var states: [String: FeedState]

    /// The User-Agent sent to the sources: a generic name, no personal or machine details.
    public static let userAgent = "PhishingDetector/0.1 (macOS; blocklist updater)"
    /// Responses bigger than this are rejected (the largest feed is a few MB).
    public static let maxBytes = 50 * 1024 * 1024

    public init(folder: URL, http: any HTTPFetching, feeds: [Feed] = Feed.all, now: @escaping @Sendable () -> Date = { Date() }) {
        self.folder = folder
        self.http = http
        self.feeds = feeds
        self.now = now
        self.states = Self.loadStates(from: folder)
    }

    public func state(of feed: Feed) -> FeedState {
        states[feed.id] ?? FeedState()
    }

    /// The newest successful update across all feeds, for the menu.
    public var lastUpdated: Date? {
        states.values.compactMap(\.lastUpdated).max()
    }

    public func localCopy(of feed: Feed) -> URL {
        folder.appending(path: "\(feed.id).txt")
    }

    /// Updates every feed that is due. `force` ignores the minimum interval (not the conditional headers).
    @discardableResult
    public func updateAll(force: Bool = false) async -> [String: Outcome] {
        var outcomes: [String: Outcome] = [:]
        for feed in feeds {
            outcomes[feed.id] = await update(feed, force: force)
        }
        return outcomes
    }

    public func update(_ feed: Feed, force: Bool = false) async -> Outcome {
        var state = self.state(of: feed)
        let time = now()
        if !force, let checked = state.lastChecked, time.timeIntervalSince(checked) < feed.minimumInterval {
            return .skippedTooSoon
        }

        var request = URLRequest(url: feed.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        // Only send validators when the local copy still exists, or a 304 would leave us with nothing.
        if FileManager.default.fileExists(atPath: localCopy(of: feed).path) {
            if let etag = state.etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
            if let modified = state.lastModified { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        }

        let outcome: Outcome
        do {
            let (data, response) = try await http.fetch(request)
            switch response.statusCode {
            case 304:
                outcome = .notModified
            case 200:
                guard data.count <= Self.maxBytes else { throw FeedError.tooLarge }
                let entries = FeedParser.parse(data, format: feed.format)
                // An empty 200 is more likely an outage page than an empty list: keep the old copy.
                guard entries.count > 0 else { throw FeedError.empty }
                try writeAtomically(data, to: localCopy(of: feed))
                state.etag = response.value(forHTTPHeaderField: "ETag")
                state.lastModified = response.value(forHTTPHeaderField: "Last-Modified")
                state.entryCount = entries.count
                state.lastUpdated = time
                outcome = .updated(entries: entries.count)
            default:
                throw FeedError.status(response.statusCode)
            }
            state.lastError = nil
        } catch {
            state.lastError = Self.describe(error)
            outcome = .failed(state.lastError!)
        }
        state.lastChecked = time
        states[feed.id] = state
        saveStates()
        return outcome
    }

    /// The entries of the local copy, or empty when there is none yet.
    public func entries(of feed: Feed) -> FeedEntries {
        guard let data = try? Data(contentsOf: localCopy(of: feed)) else { return FeedEntries() }
        return FeedParser.parse(data, format: feed.format)
    }

    // MARK: - Storage

    enum FeedError: Error {
        case status(Int)
        case empty
        case tooLarge
    }

    private static func describe(_ error: any Error) -> String {
        switch error {
        case FeedError.status(let code): "HTTP \(code)"
        case FeedError.empty: "empty list"
        case FeedError.tooLarge: "response too large"
        case let error as URLError: "network error \(error.code.rawValue)"
        default: String(describing: type(of: error))
        }
    }

    private var stateFile: URL { folder.appending(path: "state.json") }

    private static func loadStates(from folder: URL) -> [String: FeedState] {
        guard let data = try? Data(contentsOf: folder.appending(path: "state.json")),
              let states = try? JSONDecoder.feed.decode([String: FeedState].self, from: data)
        else { return [:] }
        return states
    }

    private func saveStates() {
        guard let data = try? JSONEncoder.feed.encode(states) else { return }
        try? writeAtomically(data, to: stateFile)
    }

    private func writeAtomically(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}

private extension JSONEncoder {
    static var feed: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var feed: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
