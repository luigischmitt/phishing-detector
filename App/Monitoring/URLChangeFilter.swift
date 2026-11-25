import Foundation

enum URLNormalizer {
    /// Turns what a browser reports into a URL worth analyzing: http(s) with a host,
    /// without the fragment (moving within a page isn't a new page). Everything else
    /// (empty tabs, `about:`, `chrome://`, `favorites://`) returns `nil`.
    static func normalize(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }
        components.fragment = nil
        return components.url
    }
}

/// Lets an event through only when the URL differs from the last one it let through.
struct URLChangeFilter {
    private var last: (browser: Browser, url: URL)?

    mutating func accept(browser: Browser, url: URL) -> Bool {
        if let last, last.browser == browser, last.url == url { return false }
        last = (browser, url)
        return true
    }
}
