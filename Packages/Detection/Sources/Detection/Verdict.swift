/// Outcome of analyzing a URL or text.
///
/// Only `suspicious` and `phishing` ever surface to the user (the mascot stays
/// hidden for `safe`), and `Comparable` follows increasing severity.
public enum Verdict: Int, Comparable, Sendable, CaseIterable {
    case safe
    case suspicious
    case phishing

    public static func < (lhs: Verdict, rhs: Verdict) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Whether this verdict should trigger an alert to the user.
    public var shouldAlert: Bool { self >= .suspicious }
}
