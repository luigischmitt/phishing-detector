import Detection
import Foundation
import Testing
@testable import PhishingDetector

/// A hand-built accessibility tree, standing in for Mail or a Gmail tab.
struct FakeNode: TextTreeNode {
    var role: String
    var value: String?
    var title: String?
    var url: URL?
    var children: [FakeNode] = []

    static func text(_ value: String) -> FakeNode { FakeNode(role: "AXStaticText", value: value) }
    static func group(_ children: FakeNode...) -> FakeNode { FakeNode(role: "AXGroup", children: children) }
    static func link(_ url: String, _ label: String) -> FakeNode {
        FakeNode(role: "AXLink", url: URL(string: url), children: [.text(label)])
    }
}

@Suite("ScreenTextExtractor")
struct ScreenTextExtractorTests {
    private let extractor = ScreenTextExtractor()

    /// Mail.app: sidebar and message list are native outlines/tables; the message is a web area.
    private var mailWindow: FakeNode {
        FakeNode(role: "AXWindow", title: "Inbox", children: [
            FakeNode(role: "AXToolbar", children: [FakeNode(role: "AXButton", title: "Reply")]),
            FakeNode(role: "AXOutline", children: [.text("Inbox"), .text("Sent")]),
            FakeNode(role: "AXTable", children: [.text("Another email: Your Amazon order")]),
            FakeNode(role: "AXWebArea", children: [
                .text("De: Itaú <alerta@itau-seguranca.com>"),
                .group(.text("Seu Pix foi bloqueado."), .text("Para liberar, acesse")),
                .link("https://verifica.ru/pix", "www.itau.com.br"),
                FakeNode(role: "AXTable", children: [.text("Layout table inside the email")]),
            ]),
        ])
    }

    @Test func keepsTheMessageAndSkipsTheChrome() {
        let screen = extractor.extract(from: mailWindow)
        #expect(screen.text.contains("Seu Pix foi bloqueado."))
        #expect(screen.text.contains("Layout table inside the email"))
        #expect(!screen.text.contains("Reply"))
        #expect(!screen.text.contains("Sent"))
        #expect(!screen.text.contains("Amazon"))
        #expect(!screen.isTruncated)
    }

    @Test func linksKeepTheirVisibleText() {
        let screen = extractor.extract(from: mailWindow)
        #expect(screen.links.count == 1)
        #expect(screen.links.first?.url.absoluteString == "https://verifica.ru/pix")
        #expect(screen.links.first?.text == "www.itau.com.br")
        #expect(screen.text.contains("www.itau.com.br"))
    }

    @Test func ignoresNonWebLinks() {
        let tree = FakeNode.group(FakeNode(role: "AXLink", url: URL(string: "mailto:a@b.com"), children: [.text("a@b.com")]))
        #expect(extractor.extract(from: tree).links.isEmpty)
    }

    @Test func stopsAtTheCharacterLimit() {
        var small = ScreenTextExtractor()
        small.maxCharacters = 10
        let screen = small.extract(from: FakeNode.group(.text("0123456789abcdef"), .text("more")))
        #expect(screen.text == "0123456789")
        #expect(screen.isTruncated)
    }

    @Test func stopsAtTheNodeLimit() {
        var small = ScreenTextExtractor()
        small.maxNodes = 3
        let screen = small.extract(from: FakeNode.group(.text("a"), .text("b"), .text("c"), .text("d")))
        #expect(screen.isTruncated)
        #expect(!screen.text.contains("d"))
    }

    @Test func fromTheScreenToAnAlert() throws {
        let screen = extractor.extract(from: mailWindow)
        let message = EmailMessageBuilder.message(from: screen, client: .mail, windowTitle: "Inbox")
        #expect(message.senderDomain == "itau-seguranca.com")
        let result = EmailEngine.default.assess(message)
        #expect(result.risk.verdict() == .phishing)
        #expect(!result.isTextOnly)
        let alert = try #require(MascotAlert(email: result, client: .mail, fingerprint: "x"))
        #expect(alert.site == "verifica.ru")
        #expect(alert.host == "verifica.ru")
        #expect(alert.source == .email(.mail))
    }
}

@Suite("EmailClient and EmailMessageBuilder")
struct EmailClientTests {
    @Test func detectsMailAndGmail() {
        #expect(EmailClient.detect(bundleID: "com.apple.mail", windowTitle: "Inbox") == .mail)
        #expect(EmailClient.detect(bundleID: "com.google.Chrome", windowTitle: "Seu Pix - me@gmail.com - Gmail") == .gmail)
        #expect(EmailClient.detect(bundleID: "com.apple.Safari", windowTitle: "Gmail") == .gmail)
        #expect(EmailClient.detect(bundleID: "com.google.Chrome", windowTitle: "GitHub") == nil)
        #expect(EmailClient.detect(bundleID: "com.apple.TextEdit", windowTitle: "x - Gmail") == nil)
    }

    /// Chrome's accessibility title adds the browser and the profile after the page title.
    @Test func detectsGmailBehindChromesSuffix() {
        let chrome = "com.google.Chrome"
        #expect(EmailClient.detect(bundleID: chrome, windowTitle: "Seu Pix foi bloqueado - me@gmail.com - Gmail - Google Chrome - Ana") == .gmail)
        #expect(EmailClient.detect(bundleID: chrome, windowTitle: "Inbox (3) - me@gmail.com - Gmail - Google Chrome") == .gmail)
        #expect(EmailClient.detect(bundleID: chrome, windowTitle: "Gmail - Google Chrome - Work - Ana") == .gmail)
        #expect(EmailClient.detect(bundleID: chrome, windowTitle: "How to use Gmail - YouTube - Google Chrome") == nil)
        #expect(EmailClient.detect(bundleID: chrome, windowTitle: "GitHub - Google Chrome - Ana") == nil)
        #expect(EmailMessageBuilder.subject(client: .gmail, windowTitle: "Seu Pix foi bloqueado - me@gmail.com - Gmail - Google Chrome - Ana") == "Seu Pix foi bloqueado")
    }

    /// Shaped like the demo email in Gmail: the forwarder's own name and address come first,
    /// the scam's "sender" is in the body, and the link shows a bank address.
    @Test func gmailDemoEmailRaisesTheFish() throws {
        let screen = ScreenText(
            text: """
            Seu Pix foi bloqueado Ana Souza <ana@example.com> to me             Itaú Unibanco <alerta@itau-seguranca.com.ru> para mim Prezado cliente,             Identificamos atividade suspeita na sua conta e seu Pix foi bloqueado. Para liberar, confirme seus dados em até 24 horas pelo endereço oficial abaixo:             www.itau.com.br/pix Caso contrário sua conta será encerrada. Equipe de Segurança Itaú
            """,
            links: [(URL(string: "https://www.itau.com.br.verifica-pix.example.ru/liberar")!, "www.itau.com.br/pix")],
            isTruncated: false
        )
        let title = "Seu Pix foi bloqueado - ana@example.com - Gmail - Google Chrome - Ana"
        let message = EmailMessageBuilder.message(from: screen, client: .gmail, windowTitle: title)
        let result = EmailEngine.default.assess(message)
        #expect(result.risk.verdict() == .phishing, "\(result.risk.reasons.map(\.message))")
        let alert = try #require(MascotAlert(email: result, client: .gmail, fingerprint: "demo"))
        #expect(alert.site == "example.ru")
    }

    /// Sent from the user's own account, with a link Gmail made out of the text: the
    /// lookalike domain in the link and the threats in the body are still enough.
    @Test func forwardedLookalikeEmailRaisesTheFish() throws {
        let screen = ScreenText(
            text: """
            Alerta Pix - Itau Ana Souza <ana@example.com> to me It looks like this message is in Portuguese Translate to English Prezado cliente, Identificamos atividade suspeita na sua conta e seu Pix foi bloqueado. Para liberar, confirme seus dados em até 24 horas pelo endereço oficial abaixo: www.itau-seguranca.com.br/pix Caso contrário sua conta será encerrada. Equipe de Segurança Itaú
            """,
            links: [(URL(string: "http://www.itau-seguranca.com.br/pix")!, "www.itau-seguranca.com.br/pix")],
            isTruncated: false
        )
        let title = "Alerta Pix - Itau - ana@example.com - Gmail - Google Chrome - Ana"
        let message = EmailMessageBuilder.message(from: screen, client: .gmail, windowTitle: title)
        let result = EmailEngine.default.assess(message)
        #expect(result.risk.verdict() == .phishing, "\(result.risk.reasons.map(\.message))")
        let alert = try #require(MascotAlert(email: result, client: .gmail, fingerprint: "forwarded"))
        #expect(alert.site == "itau-seguranca.com.br")
    }

    @Test func gmailSubjectComesFromTheTitle() {
        #expect(EmailMessageBuilder.subject(client: .gmail, windowTitle: "Seu Pix foi bloqueado - me@gmail.com - Gmail") == "Seu Pix foi bloqueado")
        #expect(EmailMessageBuilder.subject(client: .gmail, windowTitle: "A - B - me@gmail.com - Gmail") == "A - B")
        #expect(EmailMessageBuilder.subject(client: .gmail, windowTitle: "Inbox (3) - me@gmail.com - Gmail") == "Inbox (3)")
        #expect(EmailMessageBuilder.subject(client: .mail, windowTitle: "Inbox") == nil)
    }

    @Test func senderOnlyWhenPresentedAsOne() {
        #expect(EmailMessageBuilder.sender(in: "De: alerta@itau-seguranca.com Para: eu") == "alerta@itau-seguranca.com")
        #expect(EmailMessageBuilder.sender(in: "Itaú Unibanco <alerta@itau.com.br> 10:42") == "Itaú Unibanco <alerta@itau.com.br>")
        #expect(EmailMessageBuilder.sender(in: "Fale com suporte@example.com se precisar") == nil)
    }

    @Test func gmailInternalLinksAreDropped() {
        let screen = ScreenText(text: "x", links: [
            (URL(string: "https://mail.google.com/mail/u/0/#inbox")!, "Inbox"),
            (URL(string: "https://example.com/")!, "Site"),
        ], isTruncated: false)
        let message = EmailMessageBuilder.message(from: screen, client: .gmail, windowTitle: nil)
        #expect(message.links.map { $0.url.host() } == ["example.com"])
    }

    @Test func anInboxListIsTextOnly() {
        // Subjects of many emails on screen: scammy words, but no link or sender to blame.
        let screen = ScreenText(
            text: "Inbox Sua conta será bloqueada imediatamente Confirme sua senha agora Você ganhou um prêmio",
            links: [], isTruncated: false
        )
        let result = EmailEngine.default.assess(EmailMessageBuilder.message(from: screen, client: .gmail, windowTitle: "Inbox - me@gmail.com - Gmail"))
        #expect(result.isTextOnly)
    }
}
