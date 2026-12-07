import Foundation

/// Keeps the fish from nagging: an alert for a URL or an email shows once per session.
/// Sites marked as safe are filtered earlier, by `HistoryStore`, before the heuristics run.
struct AlertGate {
    private var shown: Set<String> = []

    /// Records the alert as shown when it passes.
    mutating func shouldShow(_ alert: MascotAlert) -> Bool {
        shown.insert(alert.dedupeKey).inserted
    }
}
