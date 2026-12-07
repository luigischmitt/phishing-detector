import Foundation

/// A browser the app can watch.
enum Browser: String, CaseIterable, Sendable {
    case safari
    case chrome

    var displayName: String {
        switch self {
        case .safari: "Safari"
        case .chrome: "Google Chrome"
        }
    }

    var bundleID: String {
        switch self {
        case .safari: "com.apple.Safari"
        case .chrome: "com.google.Chrome"
        }
    }
}

/// Automation (Apple Events) permission towards one browser.
enum BrowserAutomation: Equatable, Sendable {
    case notInstalled
    /// The browser is closed, so macOS can't tell us the answer.
    case notRunning
    case notDetermined
    case denied
    case granted
}

/// Everything the app needs from the user, as of the last check.
struct PermissionSnapshot: Equatable, Sendable {
    var accessibilityGranted: Bool
    var browsers: [Browser: BrowserAutomation]
    /// Optional: only the OCR fallback needs it, so it never affects `isReady`.
    var screenRecordingGranted = false

    static let unknown = PermissionSnapshot(accessibilityGranted: false, browsers: [:])

    func automation(for browser: Browser) -> BrowserAutomation {
        browsers[browser] ?? .notInstalled
    }

    var installedBrowsers: [Browser] {
        Browser.allCases.filter { automation(for: $0) != .notInstalled }
    }

    /// Whether the app may watch the screen.
    ///
    /// Needs Accessibility, plus Automation for at least one browser. Browsers we
    /// can't ask right now (closed or not installed) don't block: there is nothing
    /// to watch in them, and opening one triggers a new check.
    var isReady: Bool {
        guard accessibilityGranted else { return false }
        var anyAnswered = false
        for browser in Browser.allCases {
            switch automation(for: browser) {
            case .granted: return true
            case .denied, .notDetermined: anyAnswered = true
            case .notInstalled, .notRunning: break
            }
        }
        return !anyAnswered
    }
}
