import Detection
import Foundation
import SwiftData
import Testing
@testable import PhishingDetector

@MainActor
@Suite("HistoryStore")
struct HistoryStoreTests {
    private func alert(_ string: String) -> MascotAlert {
        let url = URL(string: string)!
        return MascotAlert(url: url, assessment: assess(url: url))!
    }

    @Test func allowlistIsBySite() {
        let store = HistoryStore(inMemory: true)
        store.allow(alert("https://itau.com.br.verifica.ru/a").site)
        #expect(store.isAllowed("verifica.ru"))
        #expect(!store.isAllowed("nubank-cliente.com"))
    }

    @Test func allowingTwiceKeepsOneEntry() throws {
        let store = HistoryStore(inMemory: true)
        store.allow("verifica.ru")
        store.allow("verifica.ru")
        #expect(try store.container.mainContext.fetchCount(FetchDescriptor<AllowedSite>()) == 1)
    }

    @Test func disallowRemovesTheSite() throws {
        let store = HistoryStore(inMemory: true)
        store.allow("verifica.ru")
        store.disallow("verifica.ru")
        #expect(!store.isAllowed("verifica.ru"))
        #expect(try store.container.mainContext.fetchCount(FetchDescriptor<AllowedSite>()) == 0)
    }

    @Test func allowlistSurvivesARestart() throws {
        let file = URL.temporaryDirectory.appending(path: "history-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            let store = HistoryStore(url: file)
            store.allow("verifica.ru")
        }
        let reopened = HistoryStore(url: file)
        #expect(reopened.isAllowed("verifica.ru"))
    }

    @Test func recordsAlertsNewestFirstWithoutTheFullURL() {
        let store = HistoryStore(inMemory: true)
        store.record(alert("https://itau.com.br.verifica.ru/login?email=ana@example.com"), at: Date(timeIntervalSince1970: 1))
        store.record(alert("https://nubank-cliente.com/"), at: Date(timeIntervalSince1970: 2))
        let recent = store.recentAlerts()
        #expect(recent.map(\.host) == ["nubank-cliente.com", "itau.com.br.verifica.ru"])
        #expect(recent[1].site == "verifica.ru")
        #expect(recent[1].verdict == .phishing)
        #expect(!recent[1].reasons.isEmpty)
        #expect(recent.allSatisfy { $0.action == .noAnswer })
    }

    @Test func keepsTheUsersAnswer() {
        let store = HistoryStore(inMemory: true)
        let record = store.record(alert("https://nubank-cliente.com/"))
        store.setAction(.markedSafe, for: record)
        #expect(store.recentAlerts().first?.action == .markedSafe)
    }

    @Test func historyIsCapped() {
        let store = HistoryStore(inMemory: true)
        let a = alert("https://nubank-cliente.com/")
        for i in 0..<(HistoryStore.maxAlerts + 5) {
            store.record(a, at: Date(timeIntervalSince1970: Double(i)))
        }
        let recent = store.recentAlerts(limit: .max)
        #expect(recent.count == HistoryStore.maxAlerts)
        #expect(recent.last?.date == Date(timeIntervalSince1970: 5))
    }

    @Test func clearHistoryKeepsTheAllowlist() {
        let store = HistoryStore(inMemory: true)
        store.record(alert("https://nubank-cliente.com/"))
        store.allow("nubank-cliente.com")
        store.clearHistory()
        #expect(store.recentAlerts().isEmpty)
        #expect(store.isAllowed("nubank-cliente.com"))
    }
}
