import Detection
import Foundation
import Testing
@testable import PhishingDetector

@Suite("MascotAlert and AlertGate")
struct AlertGateTests {
    private func alert(_ string: String) -> MascotAlert {
        let url = URL(string: string)!
        return MascotAlert(url: url, assessment: assess(url: url))!
    }

    @Test func safePagesGetNoAlert() {
        let url = URL(string: "https://www.itau.com.br/")!
        #expect(MascotAlert(url: url, assessment: assess(url: url)) == nil)
    }

    @Test func phishingAlertCarriesTheEssentials() {
        let alert = alert("https://itau.com.br.verifica.ru/login")
        #expect(alert.verdict == .phishing)
        #expect(alert.host == "itau.com.br.verifica.ru")
        #expect(alert.registrableDomain == "verifica.ru")
        #expect(alert.imageName == "MascotPhishing")
        #expect(!alert.reasons.isEmpty && alert.reasons.count <= MascotAlert.maxReasons)
    }

    @Test func suspiciousAlertUsesTheSuspiciousFish() {
        let alert = alert("http://185.23.41.7/login")
        #expect(alert.verdict == .suspicious)
        #expect(alert.imageName == "MascotSuspicious")
    }

    @Test func neverShowsTheSameURLTwice() {
        var gate = AlertGate()
        let a = alert("https://itau.com.br.verifica.ru/login")
        let first = gate.shouldShow(a)
        let second = gate.shouldShow(a)
        #expect(first)
        #expect(!second)
    }

    @Test func anotherURLOnTheSameSiteStillShows() {
        var gate = AlertGate()
        _ = gate.shouldShow(alert("https://itau.com.br.verifica.ru/a"))
        let other = gate.shouldShow(alert("https://itau.com.br.verifica.ru/b"))
        #expect(other)
    }

    @Test func markingSafeSilencesTheWholeSite() {
        var gate = AlertGate()
        let a = alert("https://itau.com.br.verifica.ru/a")
        gate.markSafe(a)
        let sameSite = gate.shouldShow(alert("https://itau.com.br.verifica.ru/b"))
        let otherSite = gate.shouldShow(alert("https://nubank-cliente.com/"))
        #expect(!sameSite)
        #expect(otherSite)
    }
}
