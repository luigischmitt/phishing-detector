import Foundation
import SQLite3
import Testing
@testable import Detection

@Suite("BlocklistIndex")
struct BlocklistIndexTests {
    private func index(urls: [String] = [], domains: [String] = [], feed: String = "OpenPhish") -> BlocklistIndex {
        var index = BlocklistIndex()
        index.add(FeedEntries(urls: urls, domains: domains), from: feed)
        return index
    }

    private func lookup(_ index: BlocklistIndex, _ string: String) -> BlocklistIndex.Match? {
        index.lookup(URL(string: string)!)
    }

    @Test func matchesNormalizedURLs() {
        let index = index(urls: ["https://Login-Itau.example.invalid/Acesso/"])
        #expect(lookup(index, "https://login-itau.example.invalid/Acesso")?.matchedOn == .url)
        #expect(lookup(index, "HTTPS://LOGIN-ITAU.EXAMPLE.INVALID:443/Acesso#top")?.feedName == "OpenPhish")
        #expect(lookup(index, "https://login-itau.example.invalid/acesso") == nil) // paths are case-sensitive
        #expect(lookup(index, "https://login-itau.example.invalid/other") == nil)
    }

    @Test func matchesDomainsAndTheirSubdomains() {
        let index = index(domains: ["pix-liberacao.invalid"], feed: "Phishing.Database")
        #expect(lookup(index, "https://pix-liberacao.invalid/") == .init(feedName: "Phishing.Database", matchedOn: .domain("pix-liberacao.invalid")))
        #expect(lookup(index, "https://www.login.pix-liberacao.invalid/x")?.matchedOn == .domain("pix-liberacao.invalid"))
        #expect(lookup(index, "https://pix-liberacao.invalid.other.invalid/") == nil)
    }

    @Test func aListedSubdomainNeverFlagsTheSharedParent() {
        // `github.io` is a public suffix: one bad site there says nothing about the rest.
        let index = index(domains: ["evil.github.io"])
        #expect(lookup(index, "https://evil.github.io/") != nil)
        #expect(lookup(index, "https://good.github.io/") == nil)
        #expect(lookup(index, "https://github.io/") == nil)
    }

    @Test func firstFeedKeepsTheCredit() {
        var index = BlocklistIndex()
        index.add(FeedEntries(domains: ["x.invalid"]), from: "OpenPhish")
        index.add(FeedEntries(domains: ["x.invalid"]), from: "URLhaus")
        #expect(index.domainCount == 1)
        #expect(index.lookup(URL(string: "https://x.invalid/")!)?.feedName == "OpenPhish")
    }

    @Test func emptyIndexMatchesNothing() {
        #expect(BlocklistIndex().lookup(URL(string: "https://example.com/")!) == nil)
        #expect(BlocklistIndex().isEmpty)
    }

    @Test func buildsFromTheUpdatersLocalCopies() async throws {
        let dir = URL.temporaryDirectory.appending(path: "index-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let urlFeed = Feed(id: "u", name: "OpenPhish", url: URL(string: "https://feeds.invalid/u")!, format: .urlLines,
                           minimumInterval: 3600, termsURL: URL(string: "https://feeds.invalid/t")!)
        let domainFeed = Feed(id: "d", name: "Phishing.Database", url: URL(string: "https://feeds.invalid/d")!, format: .domainLines,
                              minimumInterval: 3600, termsURL: URL(string: "https://feeds.invalid/t")!)
        let http = FakeHTTP([.init(status: 200, body: FeedFixtures.openPhish), .init(status: 200, body: FeedFixtures.domains)])
        let updater = FeedUpdater(folder: dir, http: http, feeds: [urlFeed, domainFeed])
        _ = await updater.updateAll()
        let index = await updater.buildIndex()
        #expect(index.urlCount == 2)
        #expect(index.domainCount == 2)
        #expect(index.lookup(URL(string: "https://sub.correios-taxa.invalid/pagar")!)?.feedName == "Phishing.Database")
    }
}

/// Issue #17: lookup under 1 ms, and `Set` vs SQLite measured on the same synthetic data
/// (sized like the real feeds: ~150k domains, ~50k URLs; all `.invalid`).
@Suite("Blocklist benchmark", .serialized)
struct BlocklistBenchmarkTests {
    static let domainCount = 150_000
    static let urlCount = 50_000

    static let entries: FeedEntries = {
        let domains = (0..<domainCount).map { "phish-\($0)-login.example\($0 % 97).invalid" }
        let urls = (0..<urlCount).map { "https://acesso-\($0).example\($0 % 89).invalid/conta/\($0)/verificar" }
        return FeedEntries(urls: urls, domains: domains)
    }()

    /// Half hits, half misses, with subdomains so the parent walk runs.
    static let probes: [URL] = (0..<2_000).map { i in
        i.isMultiple(of: 2)
            ? URL(string: "https://www.secure.phish-\(i * 7)-login.example\((i * 7) % 97).invalid/x")!
            : URL(string: "https://www.example-\(i).com/some/page?id=\(i)")!
    }

    private static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    @Test func setLookupIsUnderOneMillisecond() {
        let clock = ContinuousClock()
        var index = BlocklistIndex()
        let build = clock.measure { index.add(Self.entries, from: "Synthetic") }
        _ = index.lookup(Self.probes[0])

        var hits = 0
        let rounds = 10
        let elapsed = clock.measure {
            for _ in 0..<rounds { for url in Self.probes where index.lookup(url) != nil { hits += 1 } }
        }
        let perLookup = elapsed / (rounds * Self.probes.count)
        print("[blocklist] Set: build \(build) for \(index.urlCount + index.domainCount) entries, lookup \(perLookup), ~\(index.estimatedBytes / 1_048_576) MB")
        #expect(hits == rounds * Self.probes.count / 2)
        #expect(perLookup < .milliseconds(1))
        #expect(index.estimatedBytes < 50 * 1_048_576)
    }

    /// The alternative from the issue, measured for the record (not shipped).
    @Test func sqliteForComparison() throws {
        var db: OpaquePointer?
        guard sqlite3_open(":memory:", &db) == SQLITE_OK, let db else { throw CancellationError() }
        defer { sqlite3_close(db) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_exec(db, "CREATE TABLE domains (d TEXT PRIMARY KEY) WITHOUT ROWID; CREATE TABLE urls (u TEXT PRIMARY KEY) WITHOUT ROWID;", nil, nil, nil)

        let clock = ContinuousClock()
        let build = clock.measure {
            sqlite3_exec(db, "BEGIN", nil, nil, nil)
            var insert: OpaquePointer?
            sqlite3_prepare_v2(db, "INSERT OR IGNORE INTO domains VALUES (?)", -1, &insert, nil)
            for domain in Self.entries.domains {
                sqlite3_bind_text(insert, 1, domain, -1, transient)
                sqlite3_step(insert)
                sqlite3_reset(insert)
            }
            sqlite3_finalize(insert)
            sqlite3_prepare_v2(db, "INSERT OR IGNORE INTO urls VALUES (?)", -1, &insert, nil)
            for url in Self.entries.urls {
                sqlite3_bind_text(insert, 1, BlocklistIndex.normalize(url), -1, transient)
                sqlite3_step(insert)
                sqlite3_reset(insert)
            }
            sqlite3_finalize(insert)
            sqlite3_exec(db, "COMMIT", nil, nil, nil)
        }

        var query: OpaquePointer?
        sqlite3_prepare_v2(db, "SELECT 1 FROM domains WHERE d = ?", -1, &query, nil)
        defer { sqlite3_finalize(query) }
        func has(_ domain: String) -> Bool {
            sqlite3_bind_text(query, 1, domain, -1, transient)
            defer { sqlite3_reset(query) }
            return sqlite3_step(query) == SQLITE_ROW
        }
        var hits = 0
        let elapsed = clock.measure {
            for url in Self.probes {
                // Same work as the Set index: host, then parents down to two labels.
                let labels = (url.host() ?? "").split(separator: ".").map(String.init)
                for length in stride(from: labels.count, through: 2, by: -1) where has(labels.suffix(length).joined(separator: ".")) {
                    hits += 1
                    break
                }
            }
        }
        let perLookup = elapsed / Self.probes.count
        print("[blocklist] SQLite (in memory, indexed): build \(build), lookup \(perLookup)")
        #expect(hits == Self.probes.count / 2)
    }
}
