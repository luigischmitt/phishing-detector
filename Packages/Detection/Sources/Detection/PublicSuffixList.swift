import Foundation

/// The Public Suffix List (https://publicsuffix.org), bundled with the package.
///
/// Tells where a host's "registrable domain" starts: `a.b.example.co.uk` →
/// `example.co.uk`. The private section is included on purpose, so
/// `brand.pages.dev` is treated as its own domain under `pages.dev`.
public struct PublicSuffixList: Sendable {
    public static let shared = PublicSuffixList.loadBundled()

    private var rules: Set<String> = []
    private var wildcards: Set<String> = [] // "*.ck" stored as "ck"
    private var exceptions: Set<String> = [] // "!www.ck" stored as "www.ck"

    public init(contents: String) {
        for line in contents.split(whereSeparator: \.isNewline) {
            let rule = line.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            guard !rule.isEmpty, !rule.hasPrefix("//") else { continue }
            if rule.hasPrefix("!") {
                exceptions.insert(String(rule.dropFirst()))
            } else if rule.hasPrefix("*.") {
                wildcards.insert(String(rule.dropFirst(2)))
            } else {
                rules.insert(rule)
            }
        }
    }

    private static func loadBundled() -> PublicSuffixList {
        guard let url = Bundle.module.url(forResource: "public_suffix_list", withExtension: "dat"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return PublicSuffixList(contents: "") }
        return PublicSuffixList(contents: text)
    }

    /// How many trailing labels of `labels` form the public suffix (at least 1).
    public func suffixLength(of labels: [String]) -> Int {
        let count = labels.count
        // Exception rules win over everything: the suffix is the rule minus its first label.
        for i in 0..<count where exceptions.contains(labels[i...].joined(separator: ".")) {
            return count - i - 1
        }
        // Otherwise the longest matching rule wins; scanning from the left finds it first.
        for i in 0..<count {
            let candidate = labels[i...].joined(separator: ".")
            if rules.contains(candidate) { return count - i }
            if i + 1 < count, wildcards.contains(labels[(i + 1)...].joined(separator: ".")) { return count - i }
        }
        return 1 // the default rule: "*"
    }

    /// Splits a host into its registrable domain, public suffix and subdomain labels.
    /// Returns `nil` when the host is itself a public suffix (or a single label).
    public func split(labels: [String]) -> HostParts? {
        let suffix = suffixLength(of: labels)
        guard labels.count > suffix else { return nil }
        let registrableStart = labels.count - suffix - 1
        return HostParts(
            subdomains: Array(labels[..<registrableStart]),
            registrableLabel: labels[registrableStart],
            suffix: Array(labels[(registrableStart + 1)...])
        )
    }
}

public struct HostParts: Equatable, Sendable {
    public let subdomains: [String]
    /// The label owners actually register, e.g. `example` in `example.co.uk`.
    public let registrableLabel: String
    public let suffix: [String]

    public var suffixString: String { suffix.joined(separator: ".") }
    /// e.g. `example.co.uk`
    public var registrableDomain: String { registrableLabel + "." + suffixString }
}
