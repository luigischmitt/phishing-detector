import Detection
import Foundation

/// What the fish tells the user about one page.
struct MascotAlert: Equatable {
    let url: URL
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
        self.url = url
        self.host = url.host(percentEncoded: false) ?? url.absoluteString
        self.registrableDomain = assessment.registrableDomain
        self.site = HeuristicEngine.default.siteKey(for: url) ?? host
        self.score = assessment.score
        self.verdict = verdict
        self.reasons = assessment.reasons.prefix(Self.maxReasons).map(\.message)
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
