import Detection
import Foundation
import SwiftData

/// What the user did with an alert.
enum AlertAction: String, Codable, CaseIterable, Sendable {
    /// Still on screen, or replaced by another alert before anyone answered.
    case noAnswer
    case gotIt
    case markedSafe
    /// Swam away on its own after the timeout.
    case timedOut
}

/// One time the fish showed up.
///
/// Only the host is kept, never the full URL: paths and queries of phishing links
/// often carry the victim's email or a token.
@Model
final class AlertRecord {
    var date: Date
    var host: String
    /// What "This is safe" would allow (`verifica.ru` for `itau.com.br.verifica.ru`).
    var site: String
    var score: Double
    var verdictValue: Int
    var reasons: [String]
    var actionValue: String

    init(date: Date, host: String, site: String, score: Double, verdict: Verdict, reasons: [String], action: AlertAction = .noAnswer) {
        self.date = date
        self.host = host
        self.site = site
        self.score = score
        self.verdictValue = verdict.rawValue
        self.reasons = reasons
        self.actionValue = action.rawValue
    }

    var verdict: Verdict { Verdict(rawValue: verdictValue) ?? .suspicious }

    var action: AlertAction {
        get { AlertAction(rawValue: actionValue) ?? .noAnswer }
        set { actionValue = newValue.rawValue }
    }
}

/// A site the user told the fish to trust.
@Model
final class AllowedSite {
    @Attribute(.unique) var site: String
    var date: Date

    init(site: String, date: Date) {
        self.site = site
        self.date = date
    }
}
