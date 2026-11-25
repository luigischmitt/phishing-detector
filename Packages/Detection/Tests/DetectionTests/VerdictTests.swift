import Testing
@testable import Detection

@Suite("Verdict")
struct VerdictTests {
    @Test func severityIsOrdered() {
        #expect(Verdict.safe < .suspicious)
        #expect(Verdict.suspicious < .phishing)
    }

    @Test func onlySuspiciousAndPhishingAlert() {
        #expect(!Verdict.safe.shouldAlert)
        #expect(Verdict.suspicious.shouldAlert)
        #expect(Verdict.phishing.shouldAlert)
    }
}
