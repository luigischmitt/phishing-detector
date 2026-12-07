import CryptoKit
import Foundation
import Testing
@testable import Detection

/// An independent Rice encoder, so decoding is checked against values, not against itself.
enum RiceEncoder {
    static func encode(_ sorted: [UInt32], k: Int) -> (first: UInt32, data: Data, count: Int) {
        var bits: [Bool] = []
        for (previous, value) in zip(sorted, sorted.dropFirst()) {
            let delta = UInt64(value - previous)
            let q = delta >> UInt64(k)
            bits += Array(repeating: true, count: Int(q)) + [false]
            for i in 0..<k { bits.append((delta >> UInt64(i)) & 1 == 1) }
        }
        var bytes = [UInt8](repeating: 0, count: (bits.count + 7) / 8)
        for (i, bit) in bits.enumerated() where bit { bytes[i / 8] |= 1 << UInt8(i % 8) }
        return (sorted[0], Data(bytes), sorted.count - 1)
    }
}

@Suite("RiceDecoder")
struct RiceDecoderTests {
    @Test func decodesTheDocsExampleValues() throws {
        // From the Local Database page: k = 30, first 0x1d32c508, then 0x291bc542, 0xf7a502e5.
        let values: [UInt32] = [0x1D32_C508, 0x291B_C542, 0xF7A5_02E5]
        let encoded = RiceEncoder.encode(values, k: 30)
        #expect(try RiceDecoder.decode(firstValue: encoded.first, riceParameter: 30, entriesCount: encoded.count, encoded: encoded.data) == values)
    }

    @Test func roundTripsManyValues() throws {
        var generator = SystemRandomNumberGenerator()
        // Servers pick k to match the gaps: ~2^23 apart for 500 spread values, small k for dense ones.
        let spread = (0..<500).map { _ in UInt32.random(in: 0...UInt32.max, using: &generator) }.sorted()
        let dense = (0..<500).map { _ in UInt32.random(in: 0...20_000, using: &generator) }.sorted()
        for (values, k) in [(spread, 23), (spread, 28), (dense, 3), (dense, 5)] {
            let encoded = RiceEncoder.encode(values, k: k)
            #expect(try RiceDecoder.decode(firstValue: encoded.first, riceParameter: k, entriesCount: encoded.count, encoded: encoded.data) == values)
        }
    }

    @Test func singleValueAndBadInput() throws {
        #expect(try RiceDecoder.decode(firstValue: 7, riceParameter: 0, entriesCount: 0, encoded: Data()) == [7])
        #expect(throws: RiceDecoder.Failure.truncated) {
            try RiceDecoder.decode(firstValue: 1, riceParameter: 5, entriesCount: 3, encoded: Data([0x00]))
        }
    }
}

@Suite("SafeBrowsingClient")
struct SafeBrowsingClientTests {
    /// A made-up phishing URL; never fetched.
    static let badURL = URL(string: "https://login.bad-bank.invalid/conta/entrar")!
    static let badHashes = SafeBrowsingExpressions.hashPrefixes(for: badURL.absoluteString)
    static let goodURL = URL(string: "https://www.example.com/")!

    static let active = SafeBrowsingClient.Settings(isEnabled: true, apiKey: "test-key")

    static func listJSON(prefixes: [UInt32], version: String = "djE=", wait: String = "1800s", partial: Bool = false, removals: [UInt32]? = nil, checksumOf final: [UInt32]? = nil) -> Data {
        let sorted = prefixes.sorted()
        let encoded = RiceEncoder.encode(sorted, k: 28)
        var json: [String: Any] = [
            "name": "se-4b", "version": version, "partialUpdate": partial, "minimumWaitDuration": wait,
            "additionsFourBytes": ["firstValue": encoded.first, "riceParameter": 28, "entriesCount": encoded.count, "encodedData": encoded.data.base64EncodedString()],
        ]
        if let removals {
            let r = RiceEncoder.encode(removals.sorted(), k: 3)
            json["compressedRemovals"] = ["firstValue": r.first, "riceParameter": 3, "entriesCount": r.count, "encodedData": r.data.base64EncodedString()]
        }
        if let final { json["sha256Checksum"] = SafeBrowsingClient.checksum(final.sorted()).base64EncodedString() }
        return try! JSONSerialization.data(withJSONObject: json)
    }

    static func searchJSON(fullHashes: [Data], cache: String = "300s") -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "fullHashes": fullHashes.map { ["fullHash": $0.base64EncodedString(), "fullHashDetails": [["threatType": "SOCIAL_ENGINEERING"]]] },
            "cacheDuration": cache,
        ])
    }

    /// Some random prefixes plus the bad URL's host prefix.
    static var listPrefixes: [UInt32] { [12, 99_999, 4_000_000_000, badHashes[0].prefix] }

    @Test func offByDefaultAndWithoutAKey() async throws {
        #expect(!SafeBrowsingClient.Settings().isActive)
        #expect(!SafeBrowsingClient.Settings(isEnabled: true, apiKey: "  ").isActive)
        let http = FakeHTTP([])
        let client = SafeBrowsingClient(settings: .init(), http: http)
        try await client.refreshList()
        #expect(await client.check(Self.badURL) == .notFlagged)
        #expect(http.requests.isEmpty) // disabled: not a single call to Google
    }

    @Test func flagsAListedURLSendingOnlyPrefixes() async throws {
        let http = FakeHTTP([
            .init(status: 200, body: Self.listJSON(prefixes: Self.listPrefixes, checksumOf: Self.listPrefixes)),
            .init(status: 200, body: Self.searchJSON(fullHashes: [Self.badHashes[0].fullHash])),
        ])
        let client = SafeBrowsingClient(settings: Self.active, http: http)
        try await client.refreshList()
        #expect(await client.prefixCount == 4)
        #expect(await client.check(Self.badURL) == .flagged(threat: "SOCIAL_ENGINEERING"))

        let search = try #require(http.requests.last?.url)
        #expect(search.path().hasSuffix("/v5/hashes:search"))
        let query = URLComponents(url: search, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let sent = query.filter { $0.name == "hashPrefixes" }.compactMap { $0.value.flatMap { Data(base64Encoded: $0) } }
        #expect(!sent.isEmpty && sent.allSatisfy { $0.count == 4 })
        // The URL itself never leaves the Mac.
        #expect(!search.absoluteString.contains("bad-bank"))
        #expect(http.requests.allSatisfy { !($0.url?.absoluteString.contains("bad-bank") ?? true) })
    }

    @Test func noLocalMatchMeansNoCall() async throws {
        let http = FakeHTTP([.init(status: 200, body: Self.listJSON(prefixes: [1, 2, 3]))])
        let client = SafeBrowsingClient(settings: Self.active, http: http)
        try await client.refreshList()
        #expect(await client.check(Self.goodURL) == .notFlagged)
        #expect(http.requests.count == 1) // only the list download
    }

    @Test func prefixCollisionWithoutFullHashIsNotFlaggedAndCached() async throws {
        let http = FakeHTTP([
            .init(status: 200, body: Self.listJSON(prefixes: Self.listPrefixes)),
            .init(status: 200, body: Self.searchJSON(fullHashes: [Data(repeating: 0xAB, count: 32)])),
        ])
        let client = SafeBrowsingClient(settings: Self.active, http: http)
        try await client.refreshList()
        #expect(await client.check(Self.badURL) == .notFlagged)
        #expect(await client.check(Self.badURL) == .notFlagged)
        #expect(http.requests.count == 2) // second check answered from the cache
    }

    @Test func errorsMeanNotFlagged() async throws {
        let http = FakeHTTP([
            .init(status: 200, body: Self.listJSON(prefixes: Self.listPrefixes)),
            .init(status: 403),
        ])
        let client = SafeBrowsingClient(settings: Self.active, http: http)
        try await client.refreshList()
        #expect(await client.check(Self.badURL) == .notFlagged)
    }

    @Test func respectsTheServersMinimumWait() async throws {
        let http = FakeHTTP([.init(status: 200, body: Self.listJSON(prefixes: [5], wait: "3600s"))])
        let client = SafeBrowsingClient(settings: Self.active, http: http)
        try await client.refreshList()
        try await client.refreshList()
        #expect(http.requests.count == 1)
    }

    @Test func partialUpdateAppliesRemovalsThenAdditions() async throws {
        let clock = Clock()
        let http = FakeHTTP([
            .init(status: 200, body: Self.listJSON(prefixes: [10, 20, 30], wait: "1s")),
            .init(status: 200, body: Self.listJSON(prefixes: [25], version: "djI=", partial: true, removals: [1], checksumOf: [10, 25, 30])),
        ])
        let client = SafeBrowsingClient(settings: Self.active, http: http, now: { clock.now })
        try await client.refreshList()
        clock.now += 5
        try await client.refreshList()
        #expect(await client.prefixCount == 3)
        let second = URLComponents(url: http.requests[1].url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(second.contains { $0.name == "version" && $0.value == "djE=" })
    }

    @Test func checksumMismatchDropsTheList() async throws {
        let http = FakeHTTP([.init(status: 200, body: Self.listJSON(prefixes: [1, 2], checksumOf: [9]))])
        let client = SafeBrowsingClient(settings: Self.active, http: http)
        await #expect(throws: (any Error).self) { try await client.refreshList() }
        #expect(await client.prefixCount == 0)
    }
}
