import Foundation

/// What the on-device model said about an email. Mirrors the app's `@Generable` type, so
/// the decision logic stays here, pure and testable without the model.
public struct ModelOpinion: Equatable, Sendable {
    public var verdict: Verdict
    /// The brand the email pretends to be, if any.
    public var impersonatedBrand: String?
    /// One short sentence for the fish's bubble.
    public var reason: String

    public init(verdict: Verdict, impersonatedBrand: String? = nil, reason: String) {
        self.verdict = verdict
        self.impersonatedBrand = impersonatedBrand
        self.reason = reason
    }
}

/// Layer 5: heuristics settle the clear cases; the model only settles the gray ones.
public enum SecondOpinion {
    /// The final call on an email.
    public struct Decision: Equatable, Sendable {
        public let verdict: Verdict
        /// Strongest first; the model's own words lead when it decided.
        public let reasons: [String]
        public let decidedByModel: Bool
    }

    /// Without an opinion (no Apple Intelligence, timeout, not asked), heuristics decide alone,
    /// and words alone never alert. With one, a gray case takes the model's verdict.
    public static func decide(_ heuristics: EmailAssessment, model: ModelOpinion?, thresholds: RiskThresholds = .default) -> Decision {
        let heuristicReasons = heuristics.risk.reasons.map(\.message)
        guard heuristics.needsSecondOpinion, let model else {
            let verdict = heuristics.isTextOnly ? .safe : heuristics.risk.verdict(using: thresholds)
            return Decision(verdict: verdict, reasons: heuristicReasons, decidedByModel: false)
        }
        let reason = model.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let reasons = (reason.isEmpty ? [] : [reason]) + heuristicReasons
        return Decision(verdict: model.verdict, reasons: reasons, decidedByModel: true)
    }
}

/// What the model gets to read: a short excerpt, never the whole email.
public enum ModelPrompt {
    public static let maxBodyCharacters = 600
    public static let maxLinks = 5
    public static let maxLinkLength = 120

    /// Sender, subject, the first lines of the body, the links and what the heuristics noticed.
    public static func excerpt(of email: EmailMessage, heuristics: EmailAssessment? = nil) -> String {
        var parts: [String] = []
        if let sender = email.sender { parts.append("From: \(sender)") }
        if let subject = email.subject { parts.append("Subject: \(subject)") }

        let body = email.body
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let shortBody = body.count > maxBodyCharacters ? String(body.prefix(maxBodyCharacters)) + "…" : body
        parts.append("Text:\n\(shortBody)")

        let links = email.links.prefix(maxLinks).map { link -> String in
            var url = link.url.absoluteString
            if url.count > maxLinkLength { url = String(url.prefix(maxLinkLength)) + "…" }
            if let text = link.text, text != link.url.absoluteString { return "- \(url) (shown as \"\(text.prefix(60))\")" }
            return "- \(url)"
        }
        if !links.isEmpty { parts.append("Links:\n" + links.joined(separator: "\n")) }

        if let reasons = heuristics?.risk.reasons, !reasons.isEmpty {
            parts.append("Already noticed:\n" + reasons.prefix(4).map { "- \($0.message)" }.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n\n")
    }
}
