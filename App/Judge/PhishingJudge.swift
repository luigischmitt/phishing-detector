import Detection
import Foundation
import FoundationModels

/// Asks a language model for a verdict. `FoundationModelsJudge` is the real one; tests use fakes.
protocol PhishingJudging: Sendable {
    /// Whether the model can answer right now (Apple Intelligence on, model downloaded).
    var isAvailable: Bool { get }
    func judge(excerpt: String) async throws -> ModelOpinion
}

/// The typed answer the on-device model fills in.
@Generable
struct PhishingVerdict {
    @Guide(description: "How risky the email is.")
    var risk: Risk

    @Guide(description: "The company or institution the email pretends to come from, or empty if none.")
    var impersonatedBrand: String

    @Guide(description: "One short, friendly sentence for a non-technical person explaining the decision. At most 20 words.")
    var reason: String

    @Generable
    enum Risk {
        case safe
        case suspicious
        case phishing
    }
}

/// Layer 5, on-device only: `SystemLanguageModel` runs on the Mac. The SDK's Private Cloud
/// Compute model is deliberately not used: screen content never leaves the computer.
struct FoundationModelsJudge: PhishingJudging {
    static let instructions = """
    You protect a person from phishing. You read a short excerpt of an email or document, \
    often in Brazilian Portuguese, and decide if it is a scam.

    Phishing: it pretends to be a bank, store, government agency or delivery company and pushes \
    the person to click a link, log in, confirm data, pay a fee, or give a password, token, card \
    or document photo, usually with a threat (account blocked, benefit suspended) or a prize.

    Safe: ordinary notices that ask for nothing urgent, say no action is needed, or say they never \
    ask for passwords. Order updates, receipts, newsletters, meeting invites and verification codes \
    the person asked for are safe.

    Suspicious: you are unsure. Prefer safe over suspicious when nothing is asked of the person.

    Write the reason in English, in one short friendly sentence, without technical words.
    """

    var isAvailable: Bool {
        SystemLanguageModel.default.availability == .available
    }

    func judge(excerpt: String) async throws -> ModelOpinion {
        let session = LanguageModelSession(model: .default, instructions: Self.instructions)
        var options = GenerationOptions()
        options.temperature = 0 // the same email gets the same answer
        options.maximumResponseTokens = 120
        let response = try await session.respond(to: excerpt, generating: PhishingVerdict.self, options: options)
        return ModelOpinion(response.content)
    }
}

extension ModelOpinion {
    init(_ verdict: PhishingVerdict) {
        let brand = verdict.impersonatedBrand.trimmingCharacters(in: .whitespacesAndNewlines)
        let risk: Verdict = switch verdict.risk {
        case .safe: .safe
        case .suspicious: .suspicious
        case .phishing: .phishing
        }
        self.init(verdict: risk, impersonatedBrand: brand.isEmpty ? nil : brand, reason: verdict.reason)
    }
}
