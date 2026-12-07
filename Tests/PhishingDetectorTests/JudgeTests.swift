import Detection
import Foundation
import Testing
@testable import PhishingDetector

/// A model that answers from a script, optionally slowly.
final class ScriptedJudge: PhishingJudging, @unchecked Sendable {
    var isAvailable: Bool
    let opinion: ModelOpinion
    let delay: Duration
    private(set) var excerpts: [String] = []
    private let lock = NSLock()

    init(isAvailable: Bool = true, opinion: ModelOpinion = ModelOpinion(verdict: .phishing, reason: "It asks for your password."), delay: Duration = .zero) {
        self.isAvailable = isAvailable
        self.opinion = opinion
        self.delay = delay
    }

    func judge(excerpt: String) async throws -> ModelOpinion {
        lock.withLock { excerpts.append(excerpt) }
        if delay > .zero { try await Task.sleep(for: delay) }
        return opinion
    }
}

@MainActor
@Suite("JudgeQueue")
struct JudgeQueueTests {
    private func ask(_ queue: JudgeQueue, _ excerpt: String) async -> (ModelOpinion?, JudgeQueue.Timing) {
        await withCheckedContinuation { continuation in
            queue.ask(excerpt) { continuation.resume(returning: ($0, $1)) }
        }
    }

    @Test func answersWhenAvailable() async {
        let judge = ScriptedJudge()
        let (opinion, timing) = await ask(JudgeQueue(judge: judge), "x")
        #expect(opinion?.verdict == .phishing)
        #expect(!timing.timedOut)
    }

    @Test func unavailableModelAnswersNilWithoutCalling() async {
        let judge = ScriptedJudge(isAvailable: false)
        let (opinion, _) = await ask(JudgeQueue(judge: judge), "x")
        #expect(opinion == nil)
        #expect(judge.excerpts.isEmpty)
    }

    @Test func slowModelTimesOut() async {
        let judge = ScriptedJudge(delay: .seconds(5))
        let (opinion, timing) = await ask(JudgeQueue(judge: judge, timeout: .milliseconds(50)), "x")
        #expect(opinion == nil)
        #expect(timing.timedOut)
    }

    @Test func oneAtATimeAndOnlyTheNewestWaits() async {
        let judge = ScriptedJudge(delay: .milliseconds(100))
        let queue = JudgeQueue(judge: judge)
        var results: [String: ModelOpinion?] = [:]
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            var remaining = 3
            for name in ["first", "second", "third"] {
                queue.ask(name) { opinion, _ in
                    results[name] = opinion
                    remaining -= 1
                    if remaining == 0 { done.resume() }
                }
            }
        }
        #expect(judge.excerpts == ["first", "third"]) // "second" was replaced while "first" ran
        #expect(results["first"]??.verdict == .phishing)
        #expect(results["second"] == .some(nil))
        #expect(results["third"]??.verdict == .phishing)
    }
}

@Suite("Model verdict mapping")
struct ModelVerdictTests {
    @Test func mapsTheGeneratedType() {
        let opinion = ModelOpinion(PhishingVerdict(risk: .suspicious, impersonatedBrand: "  ", reason: "Hmm."))
        #expect(opinion.verdict == .suspicious)
        #expect(opinion.impersonatedBrand == nil)
        #expect(ModelOpinion(PhishingVerdict(risk: .phishing, impersonatedBrand: "Nubank", reason: "x")).impersonatedBrand == "Nubank")
    }

    @Test func instructionsStayOnDevice() {
        // Guards the hard constraint: only the on-device model is ever used.
        let source = try? String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "App/Judge/PhishingJudge.swift"), encoding: .utf8)
        #expect(source?.contains("PrivateCloudComputeLanguageModel(") == false)
    }
}

@Suite("Alerts decided by the model")
struct ModelAlertTests {
    @Test func textOnlyPhishingAlertHasNoSiteToTrust() throws {
        let result = EmailEngine.default.assess(plainText: "Sua conta será bloqueada imediatamente. Clique aqui e confirme sua senha.")
        let decision = SecondOpinion.decide(result, model: ModelOpinion(verdict: .phishing, reason: "It threatens your account to get your password."))
        let alert = try #require(MascotAlert(email: result, decision: decision, client: .gmail, fingerprint: "f"))
        #expect(alert.verdict == .phishing)
        #expect(!alert.canTrust)
        #expect(alert.host == "Gmail")
        #expect(alert.reasons.first == "It threatens your account to get your password.")
    }

    @Test func withoutTheModelTheSameEmailStaysQuiet() {
        let result = EmailEngine.default.assess(plainText: "Sua conta será bloqueada imediatamente. Clique aqui e confirme sua senha.")
        #expect(MascotAlert(email: result, client: .gmail, fingerprint: "f") == nil)
    }
}
