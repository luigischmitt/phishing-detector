import Foundation

/// Decides whether an alert should be shown: never twice for the same URL in a
/// session, and never for a site the user marked as safe.
///
/// In memory for now; the persistent allowlist comes with the history issue.
struct AlertGate {
    private var shownURLs: Set<String> = []
    private var allowedSites: Set<String> = []

    /// Records the alert as shown when it passes.
    mutating func shouldShow(_ alert: MascotAlert) -> Bool {
        guard !allowedSites.contains(alert.allowKey) else { return false }
        return shownURLs.insert(alert.url.absoluteString).inserted
    }

    mutating func markSafe(_ alert: MascotAlert) {
        allowedSites.insert(alert.allowKey)
    }
}
