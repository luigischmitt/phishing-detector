/// One thing the heuristics noticed, and how much it weighs.
public enum Signal: String, CaseIterable, Sendable {
    case rawIPAddress
    case noTLS
    case unusualPort
    case punycode
    case mixedScripts
    case brandImpersonation
    case lookalikeBrand
    case deceptiveSubdomain
    case brandInSubdomain
    case typosquatting
    case linkShortener
    case riskyTLD
    /// Listed in a public phishing feed (see `BlocklistIndex`).
    case blocklisted
    // Email text (see `EmailEngine`).
    case linkTextMismatch
    case brandMismatch
    case credentialRequest
    case dataRequest
    case prize
    case accountThreat
    case urgency
    case paymentRequest

    /// Weights are combined as independent chances ("noisy-or"), so signals reinforce each other
    /// but never add up past 1: `score = 1 - Π(1 - weight)`.
    ///
    /// Weak signals sit well under the alert threshold: they matter only together with others.
    var weight: Double {
        switch self {
        case .blocklisted: 0.95 // someone already reported it as phishing
        case .lookalikeBrand: 0.80 // `аpple.com` with a Cyrillic "а", `paypa1.com`
        case .deceptiveSubdomain: 0.80 // `itau.com.br.verifica.ru`
        case .brandImpersonation: 0.75 // `nubank-cliente.com`, `mercadolivre.cm.br`
        case .typosquatting: 0.65 // `mercadolvre.com`: one letter off a brand
        case .rawIPAddress: 0.50 // `http://185.23.41.7/login`
        case .mixedScripts: 0.40 // Latin letters mixed with Cyrillic or Greek
        case .brandInSubdomain: 0.40 // `itau.verifica.ru`: could be innocent, so weak
        case .punycode: 0.30 // `xn--…`: legitimate IDNs exist
        case .linkShortener: 0.20
        case .unusualPort: 0.15
        case .riskyTLD: 0.15
        case .noTLS: 0.10
        case .linkTextMismatch: 0.70 // shows `itau.com.br`, points to `verifica.ru`
        case .brandMismatch: 0.55 // says it's the Correios, links to `correios-taxa.com`
        case .credentialRequest: 0.45 // "confirme sua senha", "informe os dados do cartão"
        case .dataRequest: 0.30 // "confirme seus dados", "clique aqui"
        case .prize: 0.35 // "você foi sorteado"
        case .accountThreat: 0.30 // "sua conta será bloqueada"
        case .urgency: 0.25 // "em até 24 horas", "imediatamente"
        case .paymentRequest: 0.25 // "pague a taxa"
        }
    }
}

/// A human-readable explanation of one signal, for the mascot's speech bubble.
public struct Reason: Equatable, Sendable {
    public let signal: Signal
    public let message: String
}

/// Where the score becomes a verdict. Conservative by default: a false alarm costs
/// more than a miss.
public struct RiskThresholds: Equatable, Sendable {
    public var suspicious: Double
    public var phishing: Double

    public init(suspicious: Double = 0.5, phishing: Double = 0.7) {
        self.suspicious = suspicious
        self.phishing = phishing
    }

    public static let `default` = RiskThresholds()
}

public struct RiskAssessment: Equatable, Sendable {
    /// 0 (nothing odd) to 1 (certain).
    public let score: Double
    /// Strongest first.
    public let reasons: [Reason]
    /// The site's registrable domain (`example.co.uk`), when the host has one.
    public let registrableDomain: String?

    public init(score: Double, reasons: [Reason], registrableDomain: String? = nil) {
        self.score = score
        self.reasons = reasons
        self.registrableDomain = registrableDomain
    }

    public static let safe = RiskAssessment(score: 0, reasons: [])

    public func verdict(using thresholds: RiskThresholds = .default) -> Verdict {
        if score >= thresholds.phishing { return .phishing }
        if score >= thresholds.suspicious { return .suspicious }
        return .safe
    }
}
