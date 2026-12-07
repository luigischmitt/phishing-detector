import Detection
import Foundation
import Testing
@testable import PhishingDetector

@MainActor
@Suite("SafeBrowsingModel")
struct SafeBrowsingModelTests {
    final class NoNetwork: HTTPFetching, @unchecked Sendable {
        private let lock = NSLock()
        private(set) var calls = 0
        func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            lock.withLock { calls += 1 }
            throw URLError(.notConnectedToInternet)
        }
    }

    @Test func offByDefaultAndNeverCallsGoogle() async {
        let http = NoNetwork()
        let model = SafeBrowsingModel(client: SafeBrowsingClient(settings: .init(), http: http), persist: false)
        #expect(!model.settings.isEnabled)
        #expect(await model.check(URL(string: "https://anything.invalid/")!) == .notFlagged)
        #expect(http.calls == 0)
    }

    @Test func aMatchBecomesAPhishingAlert() throws {
        let url = URL(string: "https://quiet.invalid/login")!
        let flagged = SafeBrowsingVerdict.assessment(adding: assess(url: url), url: url)
        let alert = try #require(MascotAlert(url: url, assessment: flagged))
        #expect(alert.verdict == .phishing)
        #expect(alert.reasons.first == "Google Safe Browsing lists this address as a scam site.")
    }
}
