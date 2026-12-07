import Foundation
import Testing
@testable import Detection

/// One test per signal, plus the examples from the issue.
@Suite("HeuristicEngine signals")
struct HeuristicEngineTests {
    private func assess(_ string: String) -> RiskAssessment {
        HeuristicEngine.default.assess(url: URL(string: string)!)
    }
    private func signals(_ string: String) -> Set<Signal> {
        Set(assess(string).reasons.map(\.signal))
    }
    private func verdict(_ string: String) -> Verdict {
        assess(string).verdict()
    }

    // MARK: Examples from the issue

    @Test func nubankLookalikeIsPhishing() {
        #expect(verdict("https://nubank-cliente.com/login") == .phishing)
    }

    @Test func homographPunycodeIsPhishing() {
        // xn--pple-43d.com is "аpple.com" with a Cyrillic "а".
        let result = assess("https://xn--pple-43d.com/")
        #expect(result.verdict() == .phishing)
        #expect(result.reasons.map(\.signal).contains(.punycode))
        #expect(result.reasons.map(\.signal).contains(.mixedScripts))
        #expect(result.reasons.map(\.signal).contains(.lookalikeBrand))
    }

    @Test func brandOnWrongCountryDomainIsPhishing() {
        #expect(verdict("https://mercadolivre.cm.br/") == .phishing)
    }

    @Test func rawIPOverHTTPIsSuspiciousButNotPhishing() {
        #expect(verdict("http://185.23.41.7/login") == .suspicious)
    }

    @Test func deceptiveSubdomainIsPhishing() {
        let result = assess("https://itau.com.br.verifica.ru/")
        #expect(result.verdict() == .phishing)
        #expect(result.reasons.first?.signal == .deceptiveSubdomain)
    }

    // MARK: Each signal

    @Test func rawIPAddress() {
        #expect(signals("https://203.0.113.9/").contains(.rawIPAddress))
        #expect(signals("https://[2001:db8::1]/").contains(.rawIPAddress))
        #expect(!signals("https://203.0.113.9.example.com/").contains(.rawIPAddress))
    }

    @Test func noTLS() {
        #expect(signals("http://example.com/").contains(.noTLS))
        #expect(!signals("https://example.com/").contains(.noTLS))
    }

    @Test func unusualPort() {
        #expect(signals("https://example.com:8443/").contains(.unusualPort))
        #expect(!signals("https://example.com:443/").contains(.unusualPort))
        #expect(!signals("http://example.com:80/").contains(.unusualPort))
    }

    @Test func punycodeAlone() {
        // "bücher.example" is a legitimate IDN: a weak signal, not an alert.
        let result = assess("https://xn--bcher-kva.example/")
        #expect(result.reasons.map(\.signal) == [.punycode])
        #expect(result.verdict() == .safe)
    }

    @Test func rawUnicodeLookalike() {
        #expect(signals("https://аpple.com/").contains(.lookalikeBrand)) // Cyrillic "а"
        #expect(signals("https://paypa1.com/").contains(.lookalikeBrand))
        #expect(signals("https://rnicrosoft.com/").contains(.lookalikeBrand))
    }

    @Test func brandInsideTheDomain() {
        #expect(signals("https://itau-seguranca.com/").contains(.brandImpersonation))
        #expect(signals("https://login-paypal.net/").contains(.brandImpersonation))
        #expect(signals("https://nubank.xyz/").contains(.brandImpersonation))
    }

    @Test func brandInSubdomainIsOnlyWeak() {
        let result = assess("https://itau.verifica.ru/")
        #expect(result.reasons.map(\.signal).contains(.brandInSubdomain))
        #expect(result.verdict() == .suspicious || result.verdict() == .safe)
        #expect(result.verdict() != .phishing)
    }

    @Test func typosquatting() {
        #expect(signals("https://mercadolvre.com/").contains(.typosquatting))
        #expect(signals("https://netflixx.com/").contains(.typosquatting))
        #expect(verdict("https://mercadolvre.com/") == .suspicious)
    }

    @Test func shortNamesAreNotTyposquats() {
        // Short words are one edit from each other all the time.
        #expect(!signals("https://adobo.com/").contains(.typosquatting))
        #expect(!signals("https://dhi.com/").contains(.typosquatting))
    }

    @Test func linkShortener() {
        #expect(signals("https://bit.ly/3abc").contains(.linkShortener))
        #expect(assess("https://bit.ly/3abc").verdict() == .safe)
    }

    @Test func riskyTLD() {
        #expect(signals("https://example.tk/").contains(.riskyTLD))
        #expect(assess("https://example.tk/").verdict() == .safe)
    }

    // MARK: Things that must stay quiet

    @Test func officialDomainsAreNotImpersonation() {
        for url in ["https://www.itau.com.br/", "https://mail.google.com/", "https://www.amazon.de/",
                    "https://accounts.google.com/", "https://www.paypal.com/signin", "https://nubank.com.br/",
                    "https://google-analytics.com/"] {
            #expect(verdict(url) == .safe, "\(url)")
        }
    }

    @Test func brandWordInsideAnotherWordIsFine() {
        #expect(verdict("https://pineapple.com/") == .safe)
        #expect(verdict("https://purchase.com/") == .safe)
    }

    @Test func unrelatedSiteHostedOnSharedDomain() {
        // `registrable` is `foo.github.io`, owned by someone else, and has nothing to do with brands.
        #expect(verdict("https://foo.github.io/") == .safe)
    }

    @Test func otherPeopleSubdomainsOfBrandSitesAreFine() {
        #expect(verdict("https://support.apple.com/") == .safe)
    }

    @Test func nonWebInputDoesNotCrash() {
        #expect(assess("mailto:someone@example.com").verdict() == .safe)
        #expect(assess("https://localhost/").verdict() == .safe)
        #expect(assess("https://com/").verdict() == .safe)
    }

    // MARK: Scoring

    @Test func scoreCombinesWithoutExceedingOne() {
        let result = assess("http://itau.com.br.verifica.tk:8080/")
        #expect(result.score > 0.85 && result.score <= 1)
        #expect(result.reasons.map(\.signal) == result.reasons.sorted { $0.signal.weight > $1.signal.weight }.map(\.signal))
    }

    @Test func thresholdsAreConfigurable() {
        let result = assess("https://mercadolvre.com/") // 0.65
        #expect(result.verdict(using: RiskThresholds(suspicious: 0.5, phishing: 0.6)) == .phishing)
        #expect(result.verdict(using: RiskThresholds(suspicious: 0.7, phishing: 0.9)) == .safe)
    }

    @Test func exposesTheRegistrableDomain() {
        #expect(assess("https://itau.com.br.verifica.ru/").registrableDomain == "verifica.ru")
        #expect(assess("https://www.example.co.uk/a").registrableDomain == "example.co.uk")
        #expect(assess("http://185.23.41.7/login").registrableDomain == nil)
    }

    @Test func siteKeyIsTheRegistrableDomainOrTheHost() {
        func key(_ string: String) -> String? { HeuristicEngine.default.siteKey(for: URL(string: string)!) }
        #expect(key("https://itau.com.br.verifica.ru/login") == "verifica.ru")
        #expect(key("https://WWW.Example.CO.UK./a") == "example.co.uk")
        #expect(key("http://185.23.41.7/login") == "185.23.41.7")
        #expect(key("http://localhost:8080/") == "localhost")
        #expect(key("file:///tmp/a.html") == nil)
    }

    @Test func siteKeyMatchesTheAssessedDomain() {
        for string in ["https://xn--pple-43d.com/", "https://nubank-cliente.com/", "https://a.b.example.co.uk/"] {
            let url = URL(string: string)!
            #expect(HeuristicEngine.default.siteKey(for: url) == HeuristicEngine.default.assess(url: url).registrableDomain)
        }
    }

    @Test func reasonsAreReadableMessages() {
        let result = assess("https://itau.com.br.verifica.ru/")
        #expect(result.reasons.first?.message.contains("Itaú") == true)
    }
}

@Suite("PublicSuffixList")
struct PublicSuffixListTests {
    private func parts(_ host: String) -> HostParts? {
        PublicSuffixList.shared.split(labels: host.split(separator: ".").map(String.init))
    }

    @Test func plainDomains() {
        #expect(parts("www.example.com")?.registrableDomain == "example.com")
        #expect(parts("example.com")?.subdomains == [])
    }

    @Test func multiLabelSuffixes() {
        #expect(parts("www.itau.com.br")?.registrableDomain == "itau.com.br")
        #expect(parts("a.b.example.co.uk")?.registrableDomain == "example.co.uk")
    }

    @Test func privateSuffixes() {
        #expect(parts("brand.pages.dev")?.registrableDomain == "brand.pages.dev")
    }

    @Test func wildcardAndException() {
        #expect(parts("a.b.c.ck")?.registrableDomain == "b.c.ck") // *.ck
        #expect(parts("www.ck")?.registrableDomain == "www.ck") // !www.ck
    }

    @Test func hostThatIsASuffix() {
        #expect(parts("com") == nil)
        #expect(parts("co.uk") == nil)
    }
}

@Suite("Punycode and lookalikes")
struct LookalikeTests {
    @Test func decodesPunycode() {
        #expect(Punycode.decode("pple-43d") == "аpple") // Cyrillic "а"
        #expect(Punycode.decode("bcher-kva") == "bücher")
        #expect(Punycode.decode("!!!") == nil)
    }

    @Test func skeletonFoldsLookalikes() {
        #expect(Lookalikes.skeleton("аpple") == "apple")
        #expect(Lookalikes.skeleton("paypa1") == "paypal")
        #expect(Lookalikes.skeleton("itaú") == "itau")
        #expect(Lookalikes.skeleton("rnicrosoft") == "microsoft")
    }

    @Test func levenshtein() {
        #expect(Lookalikes.levenshtein("kitten", "sitting") == 3)
        #expect(Lookalikes.levenshtein("", "abc") == 3)
        #expect(Lookalikes.levenshtein("same", "same") == 0)
    }
}
