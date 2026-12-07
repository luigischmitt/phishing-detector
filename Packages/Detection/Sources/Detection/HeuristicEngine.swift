import Foundation

/// Scores a URL using only the URL itself: no network, no page content.
public struct HeuristicEngine: Sendable {
    public var thresholds: RiskThresholds
    private let suffixes: PublicSuffixList

    public init(thresholds: RiskThresholds = .default, suffixes: PublicSuffixList = .shared) {
        self.thresholds = thresholds
        self.suffixes = suffixes
    }

    /// Heuristics plus the local blocklist. A listed URL is high risk on its own; the
    /// heuristics' reasons still follow, so the fish can say both "it's on a list" and why
    /// it looks fake.
    public func assess(url: URL, blocklist: BlocklistIndex?) -> RiskAssessment {
        let heuristics = assess(url: url)
        guard let match = blocklist?.lookup(url) else { return heuristics }
        let listed = Reason(signal: .blocklisted, message: "This address is on a public phishing list (\(match.feedName)).")
        return Self.assessment(from: [listed] + heuristics.reasons, registrableDomain: heuristics.registrableDomain ?? siteKey(for: url))
    }

    public func assess(url: URL) -> RiskAssessment {
        var reasons: [Reason] = []
        func flag(_ signal: Signal, _ message: String) {
            reasons.append(Reason(signal: signal, message: message))
        }

        if url.scheme?.lowercased() == "http" {
            flag(.noTLS, "The connection isn't encrypted (http).")
        }
        if let port = url.port, port != 80, port != 443 {
            flag(.unusualPort, "It uses an unusual port (\(port)).")
        }

        guard let host = Self.normalizedHost(of: url) else {
            return Self.assessment(from: reasons)
        }

        if Self.isIPAddress(host) {
            flag(.rawIPAddress, "It points to a raw IP address instead of a website name.")
            return Self.assessment(from: reasons)
        }

        let rawLabels = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let labels = rawLabels.map(Self.unicodeLabel)
        if rawLabels.contains(where: { $0.hasPrefix("xn--") }) {
            flag(.punycode, "The address uses special characters that can imitate normal letters.")
        }
        if labels.contains(where: Lookalikes.mixesScripts) {
            flag(.mixedScripts, "The address mixes alphabets (like Latin and Cyrillic) to look familiar.")
        }

        guard let parts = suffixes.split(labels: labels) else {
            return Self.assessment(from: reasons)
        }

        if linkShorteners.contains(parts.registrableDomain) {
            flag(.linkShortener, "It's a shortened link, so the real destination is hidden.")
        }
        if let tld = parts.suffix.last, riskyTLDs.contains(tld) {
            flag(.riskyTLD, "Its ending (.\(tld)) is often used by scam sites.")
        }
        if let brandReason = brandReason(for: parts) {
            reasons.append(brandReason)
        }
        return Self.assessment(from: reasons, registrableDomain: parts.registrableDomain)
    }

    /// What identifies the site behind `url` for the allowlist: its registrable domain
    /// (`itau.com.br.verifica.ru` → `verifica.ru`), else the bare host (raw IPs, single labels).
    /// Cheap and network-free, so it can run before the heuristics.
    public func siteKey(for url: URL) -> String? {
        guard let host = Self.normalizedHost(of: url) else { return nil }
        if Self.isIPAddress(host) { return host }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false).map { Self.unicodeLabel(String($0)) }
        return suffixes.split(labels: labels)?.registrableDomain ?? host
    }

    // MARK: - Brands

    /// The strongest brand-related finding, if any. One brand story is enough for the user.
    private func brandReason(for parts: HostParts) -> Reason? {
        var best: Reason?
        func consider(_ signal: Signal, _ message: String) {
            if best == nil || signal.weight > best!.signal.weight {
                best = Reason(signal: signal, message: message)
            }
        }

        let label = parts.registrableLabel
        // Computed once, not per brand: this runs on every URL and has to stay well under 1 ms.
        let words = label.split(separator: "-").map { (text: String($0), skeleton: Lookalikes.skeleton(String($0))) }
        let subdomainText = parts.subdomains.joined(separator: ".")

        for brand in Brands.all where !isOfficial(parts, for: brand) {
            let wrongSite = "This isn't \(brand.name)'s real site (\(parts.registrableDomain))."

            // The brand's own domain written inside a subdomain: itau.com.br.verifica.ru
            if !subdomainText.isEmpty, brand.officialDomains.contains(where: { containsLabels(subdomainText, $0) }) {
                consider(.deceptiveSubdomain, "It hides \(brand.name)'s address inside a longer one. \(wrongSite)")
            } else if parts.subdomains.contains(brand.token) {
                // `mercadolivre.cm.br`: the brand sits right before a tiny pseudo-domain.
                if label.count <= 2 {
                    consider(.brandImpersonation, "It uses the \(brand.name) name on a different site (\(parts.registrableDomain)).")
                } else {
                    consider(.brandInSubdomain, "It puts the \(brand.name) name in front of another site (\(parts.registrableDomain)).")
                }
            }

            for (word, skeleton) in words {
                if word == brand.token {
                    consider(.brandImpersonation, "It uses the \(brand.name) name on a different site (\(parts.registrableDomain)).")
                } else if skeleton == brand.token {
                    consider(.lookalikeBrand, "It spells \(brand.name) with lookalike characters. \(wrongSite)")
                } else if isTypo(word, of: brand.token) {
                    consider(.typosquatting, "The name is one typo away from \(brand.name). \(wrongSite)")
                }
            }
        }
        return best
    }

    private func isOfficial(_ parts: HostParts, for brand: Brand) -> Bool {
        if brand.officialDomains.contains(parts.registrableDomain) { return true }
        // google.fr, amazon.de…: the brand name alone on an ordinary country or generic domain.
        guard brand.isGlobal, parts.registrableLabel == brand.token, let tld = parts.suffix.last,
              !riskyTLDs.contains(tld)
        else { return false }
        return tld.count == 2 || ["com", "net", "org"].contains(tld)
    }

    /// `needle` appears in `haystack` as whole dot-separated labels.
    private func containsLabels(_ haystack: String, _ needle: String) -> Bool {
        ".\(haystack).".contains(".\(needle).")
    }

    /// One edit away for names of 6+ letters (two for 10+), so short words don't collide.
    private func isTypo(_ word: String, of token: String) -> Bool {
        guard token.count >= 6, word.count >= 6, word != token else { return false }
        let allowed = token.count >= 10 ? 2 : 1
        guard abs(word.count - token.count) <= allowed else { return false }
        return Lookalikes.levenshtein(word, token) <= allowed
    }

    // MARK: - Helpers

    /// Combines reasons with noisy-or. Shared with `EmailEngine`.
    static func assessment(from reasons: [Reason], registrableDomain: String? = nil) -> RiskAssessment {
        let sorted = reasons.sorted { $0.signal.weight > $1.signal.weight }
        let miss = sorted.reduce(1.0) { $0 * (1 - $1.signal.weight) }
        return RiskAssessment(score: (1 - miss).rounded(toPlaces: 3), reasons: sorted, registrableDomain: registrableDomain)
    }

    /// Lowercased, without the trailing dot; `nil` when the URL has no host.
    private static func normalizedHost(of url: URL) -> String? {
        guard var host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        return host.isEmpty ? nil : host
    }

    private static func unicodeLabel(_ label: String) -> String {
        guard label.hasPrefix("xn--") else { return label }
        return Punycode.decode(String(label.dropFirst(4))) ?? label
    }

    private static func isIPAddress(_ host: String) -> Bool {
        if host.contains(":") { return true } // IPv6 (brackets already stripped)
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        return octets.count == 4 && octets.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10, Double(places))
        return (self * factor).rounded() / factor
    }
}

/// Scores a URL with the default engine.
public func assess(url: URL) -> RiskAssessment {
    HeuristicEngine.default.assess(url: url)
}

extension HeuristicEngine {
    public static let `default` = HeuristicEngine()
}
