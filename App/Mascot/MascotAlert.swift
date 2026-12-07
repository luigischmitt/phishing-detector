import Detection
import Foundation

/// What the fish tells the user about one page or email.
struct MascotAlert: Equatable {
    enum Source: Equatable {
        case page
        case email(EmailClient)
    }

    let source: Source
    /// What the fish shows only once per session: the page, or the email's fingerprint.
    let dedupeKey: String
    /// The page's host, or for an email the host of its worst link or its sender's domain.
    let host: String
    /// The part of `host` that is the site's own domain, to highlight it.
    let registrableDomain: String?
    /// What "This is safe" remembers: the site, not the single page.
    let site: String
    let score: Double
    let verdict: Verdict
    let reasons: [String]

    static let maxReasons = 3

    /// `nil` when the assessment doesn't call for an alert.
    init?(url: URL, assessment: RiskAssessment, thresholds: RiskThresholds = .default) {
        let verdict = assessment.verdict(using: thresholds)
        guard verdict.shouldAlert else { return nil }
        self.source = .page
        self.dedupeKey = url.absoluteString
        self.host = url.host(percentEncoded: false) ?? url.absoluteString
        self.registrableDomain = assessment.registrableDomain
        self.site = HeuristicEngine.default.siteKey(for: url) ?? host
        self.score = assessment.score
        self.verdict = verdict
        self.reasons = assessment.reasons.prefix(Self.maxReasons).map(\.message)
    }

    /// `nil` when the email doesn't call for an alert, or there's nothing to point at.
    init?(email: EmailAssessment, client: EmailClient, fingerprint: String, thresholds: RiskThresholds = .default) {
        let verdict = email.risk.verdict(using: thresholds)
        guard verdict.shouldAlert, let site = email.suspectDomain else { return nil }
        self.source = .email(client)
        self.dedupeKey = "email:\(fingerprint)"
        self.host = email.worstLink?.host(percentEncoded: false) ?? site
        self.registrableDomain = site
        self.site = site
        self.score = email.risk.score
        self.verdict = verdict
        self.reasons = email.risk.reasons.prefix(Self.maxReasons).map(\.message)
    }

    var title: String {
        verdict == .phishing ? String(localized: "It's bait! Don't bite!") : String(localized: "Hmm, smells fishy")
    }

    var levelName: String {
        verdict == .phishing ? String(localized: "Phishing") : String(localized: "Suspicious")
    }

    var imageName: String {
        verdict == .phishing ? "MascotPhishing" : "MascotSuspicious"
    }
}
