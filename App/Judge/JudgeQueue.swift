import Detection
import Foundation
import OSLog

/// Runs at most one model call at a time, with a timeout. A request that arrives while one
/// is running replaces any other waiting request: only the newest email on screen matters.
@MainActor
final class JudgeQueue {
    struct Timing: Equatable {
        let elapsed: Duration
        let timedOut: Bool
    }

    private let judge: any PhishingJudging
    private let timeout: Duration
    private var isRunning = false
    private var pending: (excerpt: String, completion: (ModelOpinion?, Timing) -> Void)?

    private static let log = Logger(subsystem: "dev.luigischmitt.PhishingDetector", category: "judge")

    init(judge: any PhishingJudging = FoundationModelsJudge(), timeout: Duration = .seconds(8)) {
        self.judge = judge
        self.timeout = timeout
    }

    var isAvailable: Bool { judge.isAvailable }

    /// `completion` runs on the main actor with `nil` when the model is unavailable, failed,
    /// timed out, or the request was replaced by a newer one.
    func ask(_ excerpt: String, completion: @escaping (ModelOpinion?, Timing) -> Void) {
        guard judge.isAvailable else {
            completion(nil, Timing(elapsed: .zero, timedOut: false))
            return
        }
        if isRunning {
            pending?.completion(nil, Timing(elapsed: .zero, timedOut: false))
            pending = (excerpt, completion)
            return
        }
        run(excerpt, completion)
    }

    private func run(_ excerpt: String, _ completion: @escaping (ModelOpinion?, Timing) -> Void) {
        isRunning = true
        let judge = self.judge
        let timeout = self.timeout
        Task { [weak self] in
            let clock = ContinuousClock()
            let start = clock.now
            let outcome = await Self.withTimeout(timeout) { try await judge.judge(excerpt: excerpt) }
            let timing = Timing(elapsed: clock.now - start, timedOut: outcome == .timedOut)
            if case .failed(let message) = outcome {
                Self.log.error("Model call failed: \(message, privacy: .public)")
            }
            completion(outcome.opinion, timing)
            guard let self else { return }
            self.isRunning = false
            if let next = self.pending {
                self.pending = nil
                self.run(next.excerpt, next.completion)
            }
        }
    }

    enum Outcome: Equatable {
        case answered(ModelOpinion)
        case failed(String)
        case timedOut

        var opinion: ModelOpinion? {
            if case .answered(let opinion) = self { return opinion }
            return nil
        }
    }

    nonisolated static func withTimeout(_ timeout: Duration, _ work: @escaping @Sendable () async throws -> ModelOpinion) async -> Outcome {
        await withTaskGroup(of: Outcome.self) { group in
            group.addTask {
                do { return .answered(try await work()) } catch { return .failed(String(describing: type(of: error))) }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return .timedOut
            }
            let first = await group.next() ?? .timedOut
            group.cancelAll()
            return first
        }
    }
}
