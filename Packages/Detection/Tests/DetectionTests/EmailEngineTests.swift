import Foundation
import Testing
@testable import Detection

@Suite("EmailEngine")
struct EmailEngineTests {
    private let engine = EmailEngine.default

    private func signals(_ text: String) -> Set<Signal> {
        Set(engine.assess(plainText: text).risk.reasons.map(\.signal))
    }

    // MARK: Parsing

    @Test func parsesHeadersAndLinks() {
        let email = EmailMessage(plainText: """
        De: Itaú <alerta@itau-seguranca.com>
        Assunto: Seu Pix foi bloqueado

        Confirme em http://pix-liberacao-itau.com/confirmar. Obrigado.
        """)
        #expect(email.sender == "Itaú <alerta@itau-seguranca.com>")
        #expect(email.senderDomain == "itau-seguranca.com")
        #expect(email.subject == "Seu Pix foi bloqueado")
        #expect(email.body.hasPrefix("Confirme"))
        #expect(email.links.map(\.url.absoluteString) == ["http://pix-liberacao-itau.com/confirmar"])
    }

    @Test func findsOnlyWebLinks() {
        let links = EmailEngine.links(in: "Escreva para a@b.com ou veja https://example.com/x e ftp://old.example.com")
        #expect(links.map(\.url.absoluteString) == ["https://example.com/x"])
    }

    // MARK: Signals

    @Test func passwordRequest() {
        #expect(signals("Informe CPF e senha gov.br.").contains(.credentialRequest))
        #expect(signals("Confirme a senha do cartão.").contains(.credentialRequest))
        #expect(!signals("Clique para redefinir sua senha.").contains(.credentialRequest))
        #expect(signals("Informe os dados do seu cartão para o frete.").contains(.credentialRequest))
    }

    @Test func negatedRequestDoesNotCount() {
        #expect(!signals("Nunca pedimos senha ou dados do cartão por email.").contains(.credentialRequest))
        #expect(!signals("We will never ask for your password.").contains(.credentialRequest))
    }

    @Test func accountThreat() {
        #expect(signals("Sua conta será bloqueada.").contains(.accountThreat))
        #expect(signals("Seu benefício foi suspenso por recadastramento pendente.").contains(.accountThreat))
    }

    @Test func urgency() {
        #expect(signals("Confirme em até 24 horas.").contains(.urgency))
        #expect(signals("Regularize imediatamente.").contains(.urgency))
        #expect(!signals("Ele expira em 10 minutos.").contains(.urgency))
    }

    @Test func prizeAndPayment() {
        #expect(signals("Você foi sorteado!").contains(.prize))
        #expect(signals("Pague agora a taxa de R$ 12,90.").contains(.paymentRequest))
    }

    @Test func linksGoThroughTheURLEngine() {
        let result = engine.assess(plainText: "Acesse http://itau.com.br.verifica.ru/login")
        #expect(result.risk.reasons.map(\.signal).contains(.deceptiveSubdomain))
        #expect(result.worstLink?.host() == "itau.com.br.verifica.ru")
        #expect(result.risk.registrableDomain == "verifica.ru")
    }

    @Test func linkTextThatShowsAnotherSite() {
        let email = EmailMessage(body: "Acesse sua conta.", links: [
            EmailLink(url: URL(string: "https://verifica.ru/x")!, text: "www.itau.com.br"),
        ])
        let reasons = engine.assess(email).risk.reasons
        #expect(reasons.contains { $0.signal == .linkTextMismatch && $0.message.contains("itau.com.br") })
    }

    @Test func linkTextThatMatchesIsFine() {
        let email = EmailMessage(body: "Veja.", links: [
            EmailLink(url: URL(string: "https://www.itau.com.br/x")!, text: "itau.com.br"),
            EmailLink(url: URL(string: "https://example.com/")!, text: "Clique para ver"),
        ])
        #expect(!engine.assess(email).risk.reasons.contains { $0.signal == .linkTextMismatch })
    }

    @Test func brandFromTheWrongSender() {
        let email = EmailMessage(sender: "Correios <entrega@rastreio-br.com>", subject: "Correios: sua encomenda", body: "Veja o status.")
        #expect(engine.assess(email).risk.reasons.contains { $0.signal == .brandMismatch })
    }

    @Test func brandFromItsOwnDomainIsFine() {
        let email = EmailMessage(
            sender: "Itaú <comunicado@email.itau.com.br>", subject: "Itaú: sua fatura chegou",
            body: "Veja em https://www.itau.com.br/fatura", links: EmailEngine.links(in: "https://www.itau.com.br/fatura")
        )
        let result = engine.assess(email)
        #expect(result.risk.reasons.isEmpty, "\(result.risk.reasons.map(\.message))")
    }

    @Test func everydayAccountEmailsAreFine() {
        let cases = [
            """
            De: GitHub <noreply@github.com>
            Assunto: Redefinição de senha

            Recebemos um pedido para redefinir sua senha. Clique aqui: https://github.com/password_reset/abc
            Se não foi você, ignore este email.
            """,
            """
            Assunto: Bem-vindo ao Nubank

            Sua conta foi criada. Baixe o app em https://nubank.com.br/app e defina sua senha por lá.
            """,
            """
            Assunto: Sua fatura vence amanhã

            A fatura de dezembro vence amanhã. Pague pelo app ou veja em https://www.itau.com.br/cartoes.
            """,
        ]
        for text in cases {
            let result = engine.assess(plainText: text)
            #expect(!result.risk.verdict().shouldAlert, "\(text.prefix(40)): \(result.risk.reasons.map(\.message))")
        }
    }

    @Test func textAloneIsNeverPhishing() {
        // No link and no sender: worth a second opinion, not an alarm.
        let result = engine.assess(plainText: "Sua conta será bloqueada imediatamente. Clique aqui e confirme sua senha.")
        #expect(result.risk.verdict() != .phishing)
        #expect(result.needsSecondOpinion)
        #expect(result.isTextOnly)
    }

    @Test func aBadLinkIsEvidence() {
        let result = engine.assess(plainText: "Sua conta será bloqueada. Acesse http://nubank-validacao.top/login")
        #expect(!result.isTextOnly)
        #expect(result.suspectDomain == "nubank-validacao.top")
    }

    @Test func aBadSenderIsEvidence() {
        let email = EmailMessage(sender: "Correios <entrega@rastreio-br.com>", subject: "Correios: sua encomenda", body: "Veja o status.")
        let result = engine.assess(email)
        #expect(!result.isTextOnly)
        #expect(result.suspectDomain == "rastreio-br.com")
    }

    @Test func plainEmailNeedsNoSecondOpinion() {
        let result = engine.assess(plainText: "Oi pessoal, a reunião é quinta às 14h.")
        #expect(result.risk.score == 0)
        #expect(!result.needsSecondOpinion)
    }
}

@Suite("EmailEngine vs dataset")
struct EmailDatasetTests {
    struct Row: Decodable {
        let input: String
        let label: String
    }

    private static func load() throws -> [Row] {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "datasets/emails.jsonl")
        return try String(contentsOf: file, encoding: .utf8).split(whereSeparator: \.isNewline).map {
            try JSONDecoder().decode(Row.self, from: Data($0.utf8))
        }
    }

    @Test func catchesThePhishingAndSparesTheRest() throws {
        let rows = try Self.load()
        var report: [String] = []
        var caught = 0, alertedLegit = 0, gray = 0
        for row in rows {
            let result = EmailEngine.default.assess(plainText: row.input)
            let verdict = result.risk.verdict()
            if row.label == "phishing", verdict.shouldAlert { caught += 1 }
            if row.label == "legit", verdict.shouldAlert { alertedLegit += 1 }
            if result.needsSecondOpinion { gray += 1 }
            let subject = row.input.split(separator: "\n").first ?? ""
            report.append(String(format: "%@ %-9@ %.2f  %@", row.label == "phishing" ? "P" : "L", "\(verdict)", result.risk.score, String(subject)))
        }
        let phishing = rows.filter { $0.label == "phishing" }.count
        print("""

        ── Email heuristics vs datasets/emails.jsonl ──
        \(report.joined(separator: "\n"))
        phishing caught: \(caught)/\(phishing)   legit alerted: \(alertedLegit)/\(rows.count - phishing)   sent to the model: \(gray)
        ───────────────────────────────────────────────
        """)
        #expect(alertedLegit == 0)
        #expect(caught == phishing)
    }

    @Test func legitimateEmailsNeedNoModel() throws {
        for row in try Self.load() where row.label == "legit" {
            #expect(!EmailEngine.default.assess(plainText: row.input).needsSecondOpinion, "\(row.input.prefix(50))")
        }
    }
}
