import Foundation
import Testing
@testable import Detection

/// Runs the engine over the labeled datasets in `datasets/` and reports how it does.
@Suite("Dataset")
struct DatasetTests {
    struct Row: Decodable {
        let input: String
        let label: String
        let source: String
    }

    /// `<repo>/datasets`, found from this file's location.
    private static let datasetsDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // DetectionTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // Detection
        .deletingLastPathComponent() // Packages
        .deletingLastPathComponent() // repository root
        .appendingPathComponent("datasets")

    /// The OpenPhish file is removed before the repository goes public (see datasets/README.md).
    private static let hasPhishingFile = FileManager.default.fileExists(
        atPath: datasetsDirectory.appendingPathComponent("phishing_openphish.jsonl").path
    )

    private static func load(_ name: String) throws -> [Row] {
        let text = try String(contentsOf: datasetsDirectory.appendingPathComponent(name), encoding: .utf8)
        return try text.split(whereSeparator: \.isNewline).map {
            try JSONDecoder().decode(Row.self, from: Data($0.utf8))
        }
    }

    private let engine = HeuristicEngine.default

    private func verdict(_ row: Row) -> Verdict {
        guard let url = URL(string: row.input) else { return .safe }
        return engine.assess(url: url).verdict()
    }

    @Test func noPopularSiteIsFlagged() throws {
        let legit = try Self.load("legit_tranco.jsonl") + Self.load("legit_br.jsonl")
        #expect(legit.count >= 200)
        let flagged = legit.filter { verdict($0) != .safe }
        #expect(flagged.isEmpty, "False positives: \(flagged.map(\.input))")
    }

    @Test(.enabled(if: hasPhishingFile)) func reportsAccuracyOnTheLabeledSet() throws {
        let phishing = try Self.load("phishing_openphish.jsonl")
        let legit = try Self.load("legit_tranco.jsonl") + Self.load("legit_br.jsonl")
        #expect(phishing.count >= 200)

        let caught = phishing.filter { verdict($0) != .safe }
        let alertedLegit = legit.filter { verdict($0) != .safe }
        let truePositive = caught.count
        let falseNegative = phishing.count - caught.count
        let falsePositive = alertedLegit.count
        let trueNegative = legit.count - falsePositive
        let accuracy = Double(truePositive + trueNegative) / Double(phishing.count + legit.count)

        // The numbers go to the test log, so each run shows how the heuristics are doing.
        print("""

        ── Heuristics vs datasets (alert = suspicious or phishing) ──
        phishing: \(phishing.count)   caught: \(truePositive)   missed (false negatives): \(falseNegative)
        legit:    \(legit.count)   alerted (false positives): \(falsePositive)
        accuracy: \(String(format: "%.1f", accuracy * 100))%   recall: \(String(format: "%.1f", Double(truePositive) / Double(phishing.count) * 100))%
        ─────────────────────────────────────────────────────────────
        """)

        // Precision first: never trade a false alarm for a catch.
        #expect(falsePositive == 0)
    }

    @Test func emailsFileHasBothLabels() throws {
        let emails = try Self.load("emails.jsonl")
        #expect(emails.filter { $0.label == "phishing" }.count == 10)
        #expect(emails.filter { $0.label == "legit" }.count == 10)
    }

    @Test(.enabled(if: hasPhishingFile)) func assessingIsFast() throws {
        let urls = try Self.load("phishing_openphish.jsonl").compactMap { URL(string: $0.input) }
        _ = engine.assess(url: urls[0]) // warm up: loads the suffix list
        let clock = ContinuousClock()
        let rounds = 20
        let elapsed = clock.measure {
            for _ in 0..<rounds { for url in urls { _ = engine.assess(url: url) } }
        }
        let perCall = elapsed / (rounds * urls.count)
        print("assess(url:) averages \(perCall)")
        #expect(perCall < .milliseconds(1))
    }
}
