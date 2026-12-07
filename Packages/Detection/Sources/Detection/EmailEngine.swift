import Foundation

/// One link in an email: where it really goes and, when known, the text it shows.
public struct EmailLink: Equatable, Sendable {
    public let url: URL
    /// The visible text. `nil` when the link came from plain text, where text and target are the same.
    public let text: String?

    public init(url: URL, text: String? = nil) {
        self.url = url
        self.text = text
    }
}

/// What the screen readers (Accessibility, OCR) could make out of an email.
public struct EmailMessage: Equatable, Sendable {
    /// `Itaú <alerta@itau-seguranca.com>` or just the address.
    public var sender: String?
    public var subject: String?
    public var body: String
    /// Links found in the body, with their visible text when the reader knows it.
    public var links: [EmailLink]

    public init(sender: String? = nil, subject: String? = nil, body: String, links: [EmailLink] = []) {
        self.sender = sender
        self.subject = subject
        self.body = body
        self.links = links
    }

    /// Reads plain text the way the dataset and OCR give it: optional `De:`/`From:` and
    /// `Assunto:`/`Subject:` header lines, then the body. Links come from the text itself.
    public init(plainText: String) {
        var sender: String?
        var subject: String?
        var bodyLines: [Substring] = []
        var inHeader = true
        for line in plainText.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if inHeader, let value = Self.header(trimmed, names: ["assunto", "subject"]) {
                subject = value
            } else if inHeader, let value = Self.header(trimmed, names: ["de", "from", "remetente"]) {
                sender = value
            } else if inHeader, trimmed.isEmpty {
                continue
            } else {
                inHeader = false
                bodyLines.append(line)
            }
        }
        let body = bodyLines.joined(separator: "\n")
        self.init(sender: sender, subject: subject, body: body, links: EmailEngine.links(in: body))
    }

    private static func header(_ line: String, names: [String]) -> String? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let name = line[..<colon].lowercased()
        guard names.contains(name) else { return nil }
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    /// The domain of the sender's address, if it has one.
    public var senderDomain: String? {
        guard let sender, let at = sender.lastIndex(of: "@") else { return nil }
        let domain = sender[sender.index(after: at)...].prefix { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        return domain.isEmpty ? nil : domain.lowercased()
    }
}

/// The verdict on an email, plus what a later layer (or the fish) needs to explain it.
public struct EmailAssessment: Equatable, Sendable {
    public let risk: RiskAssessment
    /// The riskiest link, the one to show the user.
    public let worstLink: URL?
    /// Score between "clearly fine" and "clearly phishing": worth asking the on-device model.
    public let needsSecondOpinion: Bool
    /// Only the words raised the score: no bad link, sender or link text. Text read off the
    /// screen can be an inbox list, so callers may want the model's opinion before alerting.
    public let isTextOnly: Bool
    /// The domain the email really sends you to (the worst link's) or comes from.
    public let suspectDomain: String?
}

/// Layer 3 for email text: every link goes through `HeuristicEngine`, and the words
/// around them are checked for the classic scam script (threat, rush, password, prize, fee).
///
/// Text alone stays under the phishing threshold on purpose: it's the link, the sender
/// or several tells together that make an email phishing. Gray cases go to the model.
public struct EmailEngine: Sendable {
    public var thresholds: RiskThresholds
    private let urls: HeuristicEngine
    /// Links on a public phishing list count as phishing, like pages do.
    public var blocklist: BlocklistIndex?

    /// From here up to `thresholds.phishing` the heuristics aren't sure.
    public static let unsureFrom = 0.3
    /// The most the words alone can score, with no bad link or sender behind them:
    /// suspicious at worst, and then the model decides.
    public static let textOnlyCap = 0.6

    public init(thresholds: RiskThresholds = .default, urls: HeuristicEngine = .default, blocklist: BlocklistIndex? = nil) {
        self.thresholds = thresholds
        self.urls = urls
        self.blocklist = blocklist
    }

    public static let `default` = EmailEngine()

    public func assess(_ email: EmailMessage) -> EmailAssessment {
        var reasons: [Reason] = []

        // Links: the riskiest one tells the story.
        let assessed = email.links.map { (link: $0, risk: urls.assess(url: $0.url, blocklist: blocklist)) }
        let worst = assessed.max { $0.risk.score < $1.risk.score }
        if let worst { reasons += worst.risk.reasons }

        if let mismatch = assessed.lazy.compactMap({ linkTextMismatch($0.link) }).first {
            reasons.append(mismatch)
        }
        if let brand = brandMismatch(email, assessedLinks: assessed.map(\.risk)) {
            reasons.append(brand)
        }
        let hasEvidence = !reasons.isEmpty
        reasons += TextTells.find(in: [email.subject, email.body].compactMap(\.self).joined(separator: "\n"))

        // One reason per signal; strongest first.
        var seen = Set<Signal>()
        reasons = reasons.filter { seen.insert($0.signal).inserted }
        var risk = HeuristicEngine.assessment(from: reasons, registrableDomain: worst?.risk.registrableDomain)
        if !hasEvidence, risk.score > Self.textOnlyCap {
            risk = RiskAssessment(score: Self.textOnlyCap, reasons: risk.reasons, registrableDomain: risk.registrableDomain)
        }
        let verdict = risk.verdict(using: thresholds)
        return EmailAssessment(
            risk: risk,
            worstLink: worst.map(\.link.url),
            needsSecondOpinion: verdict != .phishing && risk.score >= Self.unsureFrom,
            isTextOnly: !hasEvidence,
            suspectDomain: risk.registrableDomain ?? email.senderDomain.flatMap { urls.siteKey(for: URL(string: "https://\($0)")!) }
        )
    }

    public func assess(plainText: String) -> EmailAssessment {
        assess(EmailMessage(plainText: plainText))
    }

    // MARK: - Links

    /// Web links in free text (OCR output, plain-text emails, the dataset).
    public static func links(in text: String) -> [EmailLink] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        return detector.matches(in: text, range: range).compactMap { match in
            guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  seen.insert(url.absoluteString).inserted
            else { return nil }
            return EmailLink(url: url)
        }
    }

    /// The link shows one site and opens another: `itau.com.br` → `verifica.ru`.
    private func linkTextMismatch(_ link: EmailLink) -> Reason? {
        guard let text = link.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.contains(" "),
              text.contains("."),
              let shown = URL(string: text.contains("://") ? text : "https://\(text)"),
              let shownSite = urls.siteKey(for: shown), shownSite.contains("."),
              let realSite = urls.siteKey(for: link.url),
              shownSite != realSite
        else { return nil }
        return Reason(signal: .linkTextMismatch, message: "A link shows \(shownSite) but really opens \(realSite).")
    }

    // MARK: - Brand

    /// The email says it comes from a brand (in the subject or sender) but its sender or
    /// links are elsewhere. Skipped when a link already gave the brand story.
    private func brandMismatch(_ email: EmailMessage, assessedLinks: [RiskAssessment]) -> Reason? {
        let claim = TextTells.fold([email.subject, email.sender].compactMap(\.self).joined(separator: " "))
        guard !claim.isEmpty else { return nil }
        let brandSignals: Set<Signal> = [.brandImpersonation, .lookalikeBrand, .deceptiveSubdomain, .typosquatting, .brandInSubdomain]
        if assessedLinks.contains(where: { $0.reasons.contains { brandSignals.contains($0.signal) } }) { return nil }

        for brand in Brands.all where TextTells.mentions(claim, brand: brand) {
            func official(_ domain: String) -> Bool {
                brand.officialDomains.contains(domain) || brand.officialDomains.contains { domain.hasSuffix("." + $0) }
            }
            if let domain = email.senderDomain, let site = urls.siteKey(for: URL(string: "https://\(domain)")!), !official(site) {
                return Reason(signal: .brandMismatch, message: "It says it's from \(brand.name), but it was sent from \(site).")
            }
            let sites = assessedLinks.compactMap(\.registrableDomain)
            if let other = sites.first(where: { !official($0) }), !sites.contains(where: official) {
                return Reason(signal: .brandMismatch, message: "It says it's from \(brand.name), but its link goes to \(other).")
            }
        }
        return nil
    }
}

/// The words of a scam, in Brazilian Portuguese and English. Matched on folded text
/// (lowercase, no accents), one sentence at a time, so "we never ask for your password"
/// doesn't count as asking for it.
enum TextTells {
    struct Tell: Sendable {
        let signal: Signal
        let message: String
        let patterns: [NSRegularExpression]
        /// Whether a negation in the sentence cancels it ("Nunca pedimos senha").
        var negatable = true
    }

    static let all: [Tell] = [
        // A request verb near the secret: "reset your password" links are everyday mail.
        Tell(signal: .credentialRequest, message: "It asks for your password or card details.", patterns: regexes([
            #"\b(informe|informar|confirme|confirmar|digite|digitar|envie|enviar|insira|inserir|forneca|fornecer|preencha)\b[^.!?\n]{0,40}\b(senhas?|cvv|token|codigo de seguranca|(dados|numero) do (seu )?cartao|foto (do|de um|de seu|do seu) documento)"#,
            #"\b(enter|confirm|send|provide|verify)\b[^.!?\n]{0,30}\b(password|card (number|details)|cvv|pin)\b"#,
        ])),
        Tell(signal: .dataRequest, message: "It wants you to log in or confirm your details through a link.", patterns: regexes([
            #"confirm(e|ar) (os |seus |sua |o )?(dados|cadastro|identidade|conta)"#,
            #"atualiz(e|ar) (os |seus |o |seu )?(dados|cadastro)"#, #"valid(e|ar) (o |seu |sua )?(cadastro|conta|dados)"#,
            #"recadastr"#, #"faca (o )?login"#, #"clique aqui"#,
            #"verify your (account|identity)"#, #"confirm your (account|details)"#, #"log ?in to"#,
        ])),
        Tell(signal: .accountThreat, message: "It threatens to block or close something of yours.", patterns: regexes([
            #"\b(conta|pix|cartao|beneficio|cpf|acesso|cadastro|nome|encomenda|emails?|perfil)\b[^.!?\n]{0,40}\b(bloquead|suspens|suspend|encerrad|cancelad|limitad|negativad|desativad|retid|irregular|apagad|excluid)"#,
            #"evitar (o |a )?(bloqueio|suspensao|cancelamento|encerramento)"#,
            #"account (has been |will be )?(suspended|locked|blocked|limited|closed)"#,
        ]), negatable: false),
        Tell(signal: .urgency, message: "It rushes you to act right away.", patterns: regexes([
            #"em ate \d+ ?(h|horas|minutos)\b"#, #"\bimediatamente\b"#, #"ultimo aviso"#, #"\burgente\b"#,
            #"ainda hoje"#, #"\bhoje\b[^.!?\n]{0,15}$"#, #"agora mesmo"#,
            #"\b(pague|clique|acesse|confirme|valide|validar|atualize|regularize|cancele)\b[^.!?\n]{0,40}\bagora\b"#,
            #"within \d+ hours"#, #"\bimmediately\b"#, #"final notice"#,
        ])),
        Tell(signal: .prize, message: "It promises a prize out of nowhere.", patterns: regexes([
            #"voce ganhou"#, #"foi sorteado"#, #"foi contemplado"#, #"\bpremio\b"#, #"you('ve| have) won"#,
        ]), negatable: false),
        Tell(signal: .paymentRequest, message: "It asks you to pay a fee or a bill through a link.", patterns: regexes([
            #"\bpague\b"#, #"pagamento da taxa"#, #"\btaxa de r\$"#, #"efetue o pagamento"#, #"pagar a taxa"#,
            #"pay (the|a) fee"#,
        ])),
    ]

    /// Phrases that turn a sentence into reassurance instead of a request.
    private static let negations = regexes([
        #"\bnunca\b"#, #"\bjamais\b"#, #"nao (pedimos|solicitamos|enviamos|pede|solicita)"#, #"\bnever\b"#,
        #"nenhuma acao"#, #"nao e preciso"#,
    ])

    static func find(in text: String) -> [Reason] {
        // Links out first: their dots would split sentences and their words would match.
        var plain = fold(text)
        for link in EmailEngine.links(in: plain) {
            plain = plain.replacingOccurrences(of: link.url.absoluteString, with: " link ")
        }
        plain = plain.replacingOccurrences(of: #"https?://\S+"#, with: " link ", options: .regularExpression)
        let sentences = plain.split(whereSeparator: { ".!?\n".contains($0) }).map(String.init)

        return all.compactMap { tell in
            let hit = sentences.contains { sentence in
                guard tell.patterns.contains(where: { matches($0, sentence) }) else { return false }
                return !tell.negatable || !negations.contains(where: { matches($0, sentence) })
            }
            return hit ? Reason(signal: tell.signal, message: tell.message) : nil
        }
    }

    /// Whether `text` (already folded) names the brand as a whole word.
    static func mentions(_ text: String, brand: Brand) -> Bool {
        for name in Set([fold(brand.name), brand.token]) where name.count >= 4 {
            if let regex = try? NSRegularExpression(pattern: "\\b\(NSRegularExpression.escapedPattern(for: name))\\b"),
               matches(regex, text) {
                return true
            }
        }
        return false
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func regexes(_ patterns: [String]) -> [NSRegularExpression] {
        // The patterns are constants above; a typo should fail the tests, not ship.
        patterns.map { try! NSRegularExpression(pattern: $0, options: [.anchorsMatchLines]) } // swiftlint:disable:this force_try
    }
}
