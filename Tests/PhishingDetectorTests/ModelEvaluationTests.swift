import Detection
import Foundation
import FoundationModels
import Testing
@testable import PhishingDetector

/// Runs the real on-device model over `datasets/emails.jsonl` and prints accuracy and
/// latency for `docs/foundation-models-metrics.md`.
///
/// Opt-in: set `PD_EVALUATE_MODEL=1` in the scheme's test environment (or the shell running
/// `xcodebuild test`) on a Mac with Apple Intelligence. Normal runs skip it, so they never
/// depend on the model. On-device only: nothing leaves the computer.
@Suite("Foundation Models on the dataset", .serialized)
struct ModelEvaluationTests {
    struct Row: Decodable {
        let input: String
        let label: String
    }

    static let isEnabled = ProcessInfo.processInfo.environment["PD_EVALUATE_MODEL"] == "1"
        && SystemLanguageModel.default.availability == .available

    private static func rows() throws -> [Row] {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "datasets/emails.jsonl")
        return try String(contentsOf: file, encoding: .utf8).split(whereSeparator: \.isNewline).map {
            try JSONDecoder().decode(Row.self, from: Data($0.utf8))
        }
    }

    private static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    @Test(.enabled(if: isEnabled), .timeLimit(.minutes(5)))
    func modelAloneAndCombinedOnTheDataset() async throws {
        let judge = FoundationModelsJudge()
        let clock = ContinuousClock()
        var latencies: [Double] = []
        var modelRight = 0, combinedRight = 0, modelFalseAlarms = 0, combinedFalseAlarms = 0
        var lines: [String] = []
        let rows = try Self.rows()

        for row in rows {
            let message = EmailMessage(plainText: row.input)
            let heuristics = EmailEngine.default.assess(message)
            let start = clock.now
            let opinion = try await judge.judge(excerpt: ModelPrompt.excerpt(of: message, heuristics: heuristics))
            let seconds = Self.seconds(clock.now - start)
            latencies.append(seconds)

            let isPhishing = row.label == "phishing"
            let modelAlerts = opinion.verdict.shouldAlert
            let combined = SecondOpinion.decide(heuristics, model: opinion).verdict.shouldAlert
            if modelAlerts == isPhishing { modelRight += 1 }
            if combined == isPhishing { combinedRight += 1 }
            if !isPhishing, modelAlerts { modelFalseAlarms += 1 }
            if !isPhishing, combined { combinedFalseAlarms += 1 }
            let subject = row.input.split(separator: "\n").first.map(String.init) ?? ""
            lines.append("\(isPhishing ? "P" : "L") model=\(opinion.verdict) combined=\(combined ? "alert" : "quiet") "
                + String(format: "%.2fs", seconds) + "  \(subject) — \(opinion.reason)")
        }
        let sorted = latencies.sorted()
        print("""

        ── Foundation Models vs datasets/emails.jsonl ──
        \(lines.joined(separator: "\n"))
        model alone: \(modelRight)/\(rows.count) right, \(modelFalseAlarms) false alarms
        heuristics + model (gray cases only): \(combinedRight)/\(rows.count) right, \(combinedFalseAlarms) false alarms
        latency: median \(String(format: "%.2f", sorted[sorted.count / 2])) s, max \(String(format: "%.2f", sorted.last ?? 0)) s
        ─────────────────────────────────────────────────
        """)
        // What the app ships must not cry wolf on the legitimate set.
        #expect(combinedFalseAlarms == 0)
    }
}
