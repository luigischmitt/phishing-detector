import Foundation

/// The active tab of a watched browser moved to a new URL.
struct BrowserURLEvent: Equatable, Sendable {
    let browser: Browser
    let url: URL
    /// Whether the tab is in a private window, as far as the browser tells us.
    /// Chrome reports it; Safari doesn't expose it to AppleScript, so it is always `false` there.
    /// Never store private URLs.
    let isPrivate: Bool
}
