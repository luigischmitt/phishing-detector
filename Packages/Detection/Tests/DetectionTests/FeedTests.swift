import Foundation
import Testing
@testable import Detection

/// Fixtures use the reserved `.invalid` TLD: never real phishing, never fetchable.
enum FeedFixtures {
    static let openPhish = Data("""
    https://login-itau.example.invalid/acesso
    http://nubank-validacao.invalid/login

    # comment
    not a url
    ftp://files.invalid/x
    https://login-itau.example.invalid/acesso
    """.utf8)

    static let domains = Data("""
    # Phishing.Database ACTIVE
    pix-liberacao.invalid
    0.0.0.0 Correios-Taxa.INVALID
    localhost
    bad_host!.invalid
    .leadingdot.invalid
    """.utf8)
}

@Suite("FeedParser")
struct FeedParserTests {
    @Test func urlLinesKeepOnlyWebURLsOnce() {
        let entries = FeedParser.parse(FeedFixtures.openPhish, format: .urlLines)
        #expect(entries.urls == ["https://login-itau.example.invalid/acesso", "http://nubank-validacao.invalid/login"])
        #expect(entries.domains.isEmpty)
    }

    @Test func domainLinesAcceptHostsSyntaxAndLowercase() {
        let entries = FeedParser.parse(FeedFixtures.domains, format: .domainLines)
        #expect(entries.domains == ["pix-liberacao.invalid", "correios-taxa.invalid"])
    }

    @Test func capsTheNumberOfEntries() {
        let many = Data((0..<100).map { "https://a\($0).invalid/" }.joined(separator: "\n").utf8)
        #expect(FeedParser.parse(many, format: .urlLines, maxEntries: 10).count == 10)
    }

    @Test func everyFeedIsHTTPSAndHasTerms() {
        for feed in Feed.all {
            #expect(feed.url.scheme == "https", "\(feed.id)")
            #expect(feed.termsURL.scheme == "https")
            #expect(feed.minimumInterval >= 3600)
        }
        #expect(!Feed.all.contains { $0.id.contains("phishtank") })
    }
}

/// Plays back canned responses and records the requests.
final class FakeHTTP: HTTPFetching, @unchecked Sendable {
    struct Reply {
        var status: Int
        var body: Data = Data()
        var headers: [String: String] = [:]
        var error: URLError?
    }

    private let lock = NSLock()
    private var replies: [Reply]
    private(set) var requests: [URLRequest] = []

    init(_ replies: [Reply]) {
        self.replies = replies
    }

    func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let reply: Reply = lock.withLock {
            requests.append(request)
            return replies.isEmpty ? Reply(status: 500) : replies.removeFirst()
        }
        if let error = reply.error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
        return (reply.body, response)
    }
}

final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

@Suite("FeedUpdater")
struct FeedUpdaterTests {
    private let feed = Feed(
        id: "test", name: "Test", url: URL(string: "https://feeds.invalid/list.txt")!, format: .urlLines,
        minimumInterval: 3600, termsURL: URL(string: "https://feeds.invalid/terms")!
    )

    private func folder() -> URL {
        URL.temporaryDirectory.appending(path: "feeds-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    @Test func firstDownloadStoresTheCopyAndValidators() async throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let http = FakeHTTP([.init(status: 200, body: FeedFixtures.openPhish, headers: ["ETag": "\"v1\"", "Last-Modified": "Mon, 07 Dec 2026 03:00:00 GMT"])])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [feed])

        #expect(await updater.update(feed) == .updated(entries: 2))
        let state = await updater.state(of: feed)
        #expect(state.etag == "\"v1\"")
        #expect(state.entryCount == 2)
        #expect(state.lastUpdated != nil)
        #expect(await updater.entries(of: feed).urls.count == 2)
        #expect(http.requests.first?.value(forHTTPHeaderField: "User-Agent") == FeedUpdater.userAgent)
        #expect(http.requests.first?.value(forHTTPHeaderField: "If-None-Match") == nil)
    }

    @Test func respectsTheMinimumInterval() async {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let clock = Clock()
        let http = FakeHTTP([.init(status: 200, body: FeedFixtures.openPhish), .init(status: 200, body: FeedFixtures.openPhish)])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [feed], now: { clock.now })

        _ = await updater.update(feed)
        clock.now += 600
        #expect(await updater.update(feed) == .skippedTooSoon)
        #expect(http.requests.count == 1)
        clock.now += 3600
        #expect(await updater.update(feed) == .updated(entries: 2))
    }

    @Test func sendsValidatorsAndHandlesNotModified() async {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let http = FakeHTTP([
            .init(status: 200, body: FeedFixtures.openPhish, headers: ["ETag": "\"v1\""]),
            .init(status: 304),
        ])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [feed])
        _ = await updater.update(feed)
        #expect(await updater.update(feed, force: true) == .notModified)
        #expect(http.requests.last?.value(forHTTPHeaderField: "If-None-Match") == "\"v1\"")
        #expect(await updater.entries(of: feed).urls.count == 2)
    }

    @Test func failuresKeepTheLastGoodCopy() async {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let http = FakeHTTP([
            .init(status: 200, body: FeedFixtures.openPhish),
            .init(status: 0, error: URLError(.notConnectedToInternet)),
            .init(status: 503),
            .init(status: 200, body: Data("<html>maintenance</html>".utf8)),
        ])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [feed])
        _ = await updater.update(feed)

        for _ in 0..<3 {
            if case .failed = await updater.update(feed, force: true) {} else { Issue.record("expected a failure") }
            #expect(await updater.entries(of: feed).urls.count == 2)
        }
        let state = await updater.state(of: feed)
        #expect(state.lastError == "empty list")
        #expect(state.entryCount == 2)
    }

    @Test func stateSurvivesARestart() async {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = FeedUpdater(folder: dir, http: FakeHTTP([.init(status: 200, body: FeedFixtures.openPhish, headers: ["ETag": "\"v1\""])]), feeds: [feed])
        _ = await first.update(feed)

        let http = FakeHTTP([.init(status: 304)])
        let second = FeedUpdater(folder: dir, http: http, feeds: [feed])
        #expect(await second.state(of: feed).etag == "\"v1\"")
        #expect(await second.lastUpdated != nil)
        #expect(await second.update(feed, force: true) == .notModified)
    }

    @Test func noValidatorsWhenTheCopyIsGone() async throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let http = FakeHTTP([.init(status: 200, body: FeedFixtures.openPhish, headers: ["ETag": "\"v1\""]), .init(status: 200, body: FeedFixtures.openPhish)])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [feed])
        _ = await updater.update(feed)
        try FileManager.default.removeItem(at: await updater.localCopy(of: feed))
        _ = await updater.update(feed, force: true)
        #expect(http.requests.last?.value(forHTTPHeaderField: "If-None-Match") == nil)
    }

    @Test func updateAllReportsEachFeed() async {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let other = Feed(id: "domains", name: "D", url: URL(string: "https://feeds.invalid/d.txt")!, format: .domainLines,
                         minimumInterval: 3600, termsURL: URL(string: "https://feeds.invalid/t")!)
        let http = FakeHTTP([.init(status: 200, body: FeedFixtures.openPhish), .init(status: 200, body: FeedFixtures.domains)])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [feed, other])
        let outcomes = await updater.updateAll()
        #expect(outcomes == ["test": .updated(entries: 2), "domains": .updated(entries: 2)])
    }
}
