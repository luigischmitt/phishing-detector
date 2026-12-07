import Detection
import Foundation

/// Where an email can be on screen.
enum EmailClient: String, Sendable {
    case mail
    case gmail
    /// Read by OCR from some other window (a PDF, an image).
    case screen

    var displayName: String {
        switch self {
        case .mail: "Mail"
        case .gmail: "Gmail"
        case .screen: "Screen"
        }
    }

    static let mailBundleID = "com.apple.mail"

    /// Mail.app always; a browser only while its window shows Gmail. Gmail's page titles end
    /// in " - Gmail" (`Subject - me@gmail.com - Gmail`), in every language.
    static func detect(bundleID: String?, windowTitle: String?) -> EmailClient? {
        if bundleID == mailBundleID { return .mail }
        guard let bundleID, Browser.allCases.contains(where: { $0.bundleID == bundleID }),
              let page = pageTitle(windowTitle), page.hasSuffix(" - Gmail") || page == "Gmail"
        else { return nil }
        return .gmail
    }

    /// The page's own title. Chrome's window title appends the browser and, with several
    /// profiles, the profile name: `Subject - me@gmail.com - Gmail - Google Chrome - Ana`.
    static func pageTitle(_ windowTitle: String?) -> String? {
        guard let windowTitle else { return nil }
        if let range = windowTitle.range(of: " - Google Chrome", options: .backwards) {
            return String(windowTitle[..<range.lowerBound])
        }
        return windowTitle
    }
}

/// Turns what was read from the screen into an `EmailMessage` for `EmailEngine`.
enum EmailMessageBuilder {
    static func message(from screen: ScreenText, client: EmailClient, windowTitle: String?) -> EmailMessage {
        EmailMessage(
            sender: sender(in: screen.text),
            subject: subject(client: client, windowTitle: windowTitle),
            body: screen.text,
            links: screen.links.compactMap { link in
                // Links back into the mail app itself (other conversations, labels) aren't the email's.
                isWebmail(link.url) ? nil : EmailLink(url: link.url, text: link.text)
            }
        )
    }

    /// Gmail: `Subject - me@gmail.com - Gmail` → `Subject`. Mail's window title is the
    /// mailbox's, not the message's, so there it's left to the body.
    static func subject(client: EmailClient, windowTitle: String?) -> String? {
        guard client == .gmail, let windowTitle = EmailClient.pageTitle(windowTitle) else { return nil }
        let parts = windowTitle.components(separatedBy: " - ")
        guard parts.count >= 3, parts.last == "Gmail" else { return nil }
        let subject = parts.dropLast(2).joined(separator: " - ").trimmingCharacters(in: .whitespaces)
        return subject.isEmpty ? nil : subject
    }

    /// Only an address the screen clearly presents as the sender: after `De:`/`From:`, or
    /// in angle brackets next to a name (`Itaú <alerta@…>`, the way Gmail shows it). A bare
    /// address could be the user's own, and blaming it would be a false alarm.
    static func sender(in text: String) -> String? {
        let patterns = [
            #"(?i)\b(?:de|from|remetente)\s*:\s*([^\s<>@]+@[^\s<>@]+\.[a-z]{2,})"#,
            #"(?i)\b(?:de|from|remetente)\s*:\s*([^<>\n:]{0,60}<[^\s<>@]+@[^\s<>@]+\.[a-z]{2,}>)"#,
            #"([^<>\n:.!?]{1,60}<[^\s<>@]+@[^\s<>@]+\.[a-z]{2,}>)"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text)
            else { continue }
            return text[range].trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func isWebmail(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host == "mail.google.com" || host.hasSuffix(".mail.google.com")
    }
}
