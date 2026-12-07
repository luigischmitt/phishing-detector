import CryptoKit
import Foundation

/// Safe Browsing's URL canonicalization and host-suffix / path-prefix expressions, from
/// https://developers.google.com/safe-browsing/v4/urls-hashing (unchanged in v5). Pure, so
/// the examples from that page are unit tests.
public enum SafeBrowsingExpressions {
    /// Canonical `host` and `path?query` of a URL, or `nil` when it isn't http(s) with a host.
    public struct Canonical: Equatable, Sendable {
        public let host: String
        public let path: String
        public let query: String?
        public let isIPAddress: Bool
    }

    public static func canonicalize(_ raw: String) -> Canonical? {
        // Tabs, CR and LF go; the fragment goes; then unescape until stable.
        var text = raw.trimmingCharacters(in: .whitespaces).filter { $0 != "\t" && $0 != "\r" && $0 != "\n" }
        if let hash = text.firstIndex(of: "#") { text = String(text[..<hash]) }
        guard let components = URLComponents(string: text) ?? URLComponents(string: text.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? ""),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = components.percentEncodedHost, !host.isEmpty
        else { return nil }

        host = unescapeFully(host)
        host = host.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        while host.contains("..") { host = host.replacingOccurrences(of: "..", with: ".") }
        host = host.lowercased()
        let ip = normalizeIPv4(host)
        if let ip { host = ip }
        guard !host.isEmpty else { return nil }

        var path = unescapeFully(components.percentEncodedPath)
        if path.isEmpty { path = "/" }
        path = resolveDotSegments(path)
        while path.contains("//") { path = path.replacingOccurrences(of: "//", with: "/") }

        let query = components.percentEncodedQuery.map(unescapeFully)
        return Canonical(host: escape(host), path: escape(path), query: query.map(escape), isIPAddress: ip != nil)
    }

    /// Up to 5 host suffixes × 6 path prefixes, deduplicated, in the order of the docs' examples.
    public static func expressions(for raw: String) -> [String] {
        guard let url = canonicalize(raw) else { return [] }

        var hosts = [url.host]
        if !url.isIPAddress {
            let labels = url.host.split(separator: ".").map(String.init)
            // From the last five components, drop leading ones; skip the bare TLD.
            let start = max(labels.count - 5, 1)
            if labels.count > 1 {
                for i in start..<(labels.count - 1) {
                    let suffix = labels[i...].joined(separator: ".")
                    if !hosts.contains(suffix) { hosts.append(suffix) }
                }
            }
        }

        var paths: [String] = []
        if let query = url.query { paths.append(url.path + "?" + query) }
        paths.append(url.path)
        var prefix = "/"
        paths.append(prefix)
        let parts = url.path.split(separator: "/", omittingEmptySubsequences: true)
        // Directories only: the last component is the file (or the exact path, already added).
        for part in parts.dropLast().prefix(3) {
            prefix += part + "/"
            paths.append(prefix)
        }
        var seenPaths = Set<String>()
        paths = paths.filter { seenPaths.insert($0).inserted }

        var result: [String] = []
        var seen = Set<String>()
        for host in hosts.prefix(5) {
            for path in paths.prefix(6) where seen.insert(host + path).inserted {
                result.append(host + path)
            }
        }
        return result
    }

    /// The 4-byte prefixes, big-endian, as Safe Browsing stores them.
    public static func hashPrefixes(for raw: String) -> [(expression: String, fullHash: Data, prefix: UInt32)] {
        expressions(for: raw).map { expression in
            let digest = Data(SHA256.hash(data: Data(expression.utf8)))
            let prefix = digest.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            return (expression, digest, prefix)
        }
    }

    // MARK: - Helpers

    private static func unescapeFully(_ text: String) -> String {
        var current = text
        for _ in 0..<10 {
            guard let next = current.removingPercentEncoding, next != current else { break }
            current = next
        }
        return current
    }

    /// Percent-escapes characters <= 0x20, >= 0x7F, `#` and `%`, with uppercase hex.
    private static func escape(_ text: String) -> String {
        var out = ""
        for byte in text.utf8 {
            if byte <= 0x20 || byte >= 0x7F || byte == UInt8(ascii: "#") || byte == UInt8(ascii: "%") {
                out += String(format: "%%%02X", byte)
            } else {
                out.unicodeScalars.append(Unicode.Scalar(byte))
            }
        }
        return out
    }

    private static func resolveDotSegments(_ path: String) -> String {
        var output: [Substring] = []
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        for (i, segment) in segments.enumerated() {
            if segment == "." { if i == segments.count - 1 { output.append("") }; continue }
            if segment == ".." {
                if output.count > 1 { output.removeLast() }
                if i == segments.count - 1 { output.append("") }
                continue
            }
            output.append(segment)
        }
        let joined = output.joined(separator: "/")
        return joined.hasPrefix("/") ? joined : "/" + joined
    }

    /// Accepts decimal, octal (`0` prefix) and hex (`0x`) parts, and fewer than four parts.
    static func normalizeIPv4(_ host: String) -> String? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var values: [UInt64] = []
        for part in parts {
            let text = part.lowercased()
            let value: UInt64?
            if text.hasPrefix("0x") { value = UInt64(text.dropFirst(2), radix: 16) }
            else if text.count > 1, text.hasPrefix("0") { value = UInt64(text.dropFirst(), radix: 8) }
            else { value = UInt64(text) }
            guard let value else { return nil }
            values.append(value)
        }
        // The last part fills the remaining bytes: "1.2.3" means 1.2.0.3, "3279880203" is one number.
        let leading = values.dropLast()
        guard leading.allSatisfy({ $0 <= 255 }) else { return nil }
        let remainingBytes = 4 - leading.count
        let last = values.last!
        guard last < (UInt64(1) << (8 * UInt64(remainingBytes))) else { return nil }
        var bytes = Array(leading)
        for shift in stride(from: (remainingBytes - 1) * 8, through: 0, by: -8) {
            bytes.append((last >> UInt64(shift)) & 0xFF)
        }
        return bytes.map(String.init).joined(separator: ".")
    }
}
