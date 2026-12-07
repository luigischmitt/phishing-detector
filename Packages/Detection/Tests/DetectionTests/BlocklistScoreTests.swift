import Foundation
import Testing
@testable import Detection

@Suite("Blocklist in the risk score")
struct BlocklistScoreTests {
    private let engine = HeuristicEngine.default

    private func index(_ domains: [String] = [], urls: [String] = [], feed: String = "OpenPhish") -> BlocklistIndex {
        var index = BlocklistIndex()
        index.add(FeedEntries(urls: urls, domains: domains), from: feed)
        return index
    }

    @Test func aListedURLIsPhishingEvenWithoutHeuristicSignals() {
        let url = URL(string: "https://quiet-looking.invalid/login")!
        #expect(engine.assess(url: url).verdict() == .safe)
        let result = engine.assess(url: url, blocklist: index(["quiet-looking.invalid"]))
        #expect(result.verdict() == .phishing)
        #expect(result.reasons.first?.signal == .blocklisted)
        #expect(result.reasons.first?.message == "This address is on a public phishing list (OpenPhish).")
        #expect(result.registrableDomain == "quiet-looking.invalid")
    }

    @Test func heuristicReasonsFollowTheListedOne() {
        let url = URL(string: "https://itau.com.br.verifica.invalid/login")!
        let result = engine.assess(url: url, blocklist: index(urls: ["https://itau.com.br.verifica.invalid/login"], feed: "URLhaus"))
        #expect(result.reasons.map(\.signal).prefix(2) == [.blocklisted, .deceptiveSubdomain])
        #expect(result.reasons.first?.message.contains("URLhaus") == true)
    }

    @Test func noIndexOrNoMatchChangesNothing() {
        let url = URL(string: "https://www.itau.com.br/")!
        #expect(engine.assess(url: url, blocklist: nil) == engine.assess(url: url))
        #expect(engine.assess(url: url, blocklist: index(["other.invalid"])) == engine.assess(url: url))
    }

    @Test func emailLinksUseTheBlocklistToo() {
        let email = EmailMessage(plainText: "Veja: https://quiet-looking.invalid/x")
        let withList = EmailEngine(blocklist: index(["quiet-looking.invalid"])).assess(email)
        #expect(withList.risk.verdict() == .phishing)
        #expect(!withList.isTextOnly)
        #expect(EmailEngine.default.assess(email).risk.verdict() == .safe)
    }
}
