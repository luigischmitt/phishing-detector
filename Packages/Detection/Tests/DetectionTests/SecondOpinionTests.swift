import Foundation
import Testing
@testable import Detection

@Suite("SecondOpinion")
struct SecondOpinionTests {
    private let engine = EmailEngine.default

    private var grayTextOnly: EmailAssessment {
        engine.assess(plainText: "Sua conta será bloqueada imediatamente. Clique aqui e confirme sua senha.")
    }

    @Test func theGrayCaseFromTheEngineIsTextOnly() {
        #expect(grayTextOnly.needsSecondOpinion)
        #expect(grayTextOnly.isTextOnly)
    }

    @Test func withoutTheModelWordsAloneNeverAlert() {
        let decision = SecondOpinion.decide(grayTextOnly, model: nil)
        #expect(decision.verdict == .safe)
        #expect(!decision.decidedByModel)
    }

    @Test func theModelDecidesTheGrayCase() {
        let model = ModelOpinion(verdict: .phishing, impersonatedBrand: "Itaú", reason: "It threatens to block your account and asks for your password.")
        let decision = SecondOpinion.decide(grayTextOnly, model: model)
        #expect(decision.verdict == .phishing)
        #expect(decision.decidedByModel)
        #expect(decision.reasons.first == model.reason)
        #expect(decision.reasons.count > 1) // the heuristics' reasons follow
    }

    @Test func theModelCanClearAGrayCase() {
        let decision = SecondOpinion.decide(grayTextOnly, model: ModelOpinion(verdict: .safe, reason: "A normal notice."))
        #expect(decision.verdict == .safe)
    }

    @Test func clearCasesIgnoreTheModel() {
        let phishing = engine.assess(plainText: "Seu Pix foi bloqueado. Confirme em até 24 horas: http://pix-liberacao-itau.com/confirmar")
        #expect(!phishing.needsSecondOpinion)
        let decision = SecondOpinion.decide(phishing, model: ModelOpinion(verdict: .safe, reason: "Looks fine."))
        #expect(decision.verdict == .phishing)
        #expect(!decision.decidedByModel)
    }

    @Test func emptyModelReasonFallsBackToHeuristics() {
        let decision = SecondOpinion.decide(grayTextOnly, model: ModelOpinion(verdict: .suspicious, reason: "  "))
        #expect(decision.reasons == grayTextOnly.risk.reasons.map(\.message))
    }
}

@Suite("ModelPrompt")
struct ModelPromptTests {
    @Test func includesTheEssentials() {
        let email = EmailMessage(
            sender: "Itaú <alerta@itau-seguranca.com>", subject: "Seu Pix foi bloqueado",
            body: "Prezado cliente,\n\nconfirme seus dados.",
            links: [EmailLink(url: URL(string: "https://verifica.ru/pix")!, text: "www.itau.com.br")]
        )
        let heuristics = EmailEngine.default.assess(email)
        let excerpt = ModelPrompt.excerpt(of: email, heuristics: heuristics)
        #expect(excerpt.contains("From: Itaú <alerta@itau-seguranca.com>"))
        #expect(excerpt.contains("Subject: Seu Pix foi bloqueado"))
        #expect(excerpt.contains("Prezado cliente,\nconfirme seus dados."))
        #expect(excerpt.contains("- https://verifica.ru/pix (shown as \"www.itau.com.br\")"))
        #expect(excerpt.contains("Already noticed:"))
    }

    @Test func staysShort() {
        let longBody = String(repeating: "texto longo ", count: 500)
        let links = (0..<20).map { EmailLink(url: URL(string: "https://example\($0).com/" + String(repeating: "a", count: 300))!) }
        let excerpt = ModelPrompt.excerpt(of: EmailMessage(body: longBody, links: links))
        #expect(excerpt.count < ModelPrompt.maxBodyCharacters + ModelPrompt.maxLinks * (ModelPrompt.maxLinkLength + 10) + 100)
        #expect(excerpt.components(separatedBy: "\n- ").count - 1 == ModelPrompt.maxLinks)
    }
}
