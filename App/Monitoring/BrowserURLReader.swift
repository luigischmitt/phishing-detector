import Foundation

/// Reads the active tab's URL with AppleScript.
///
/// NSAppleScript isn't thread-safe, so every call runs on one private serial queue
/// and never blocks the main thread. Each script has a 2 s timeout, so a hung browser
/// can't stall the monitor.
final class BrowserURLReader: @unchecked Sendable {
    struct Reading: Sendable {
        let url: String?
        let isPrivate: Bool
    }

    private let queue = DispatchQueue(label: "dev.luigischmitt.PhishingDetector.applescript", qos: .utility)
    private var scripts: [Browser: NSAppleScript] = [:] // only touched on `queue`

    func read(_ browser: Browser) async -> Reading? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.readNow(browser)) }
        }
    }

    private func readNow(_ browser: Browser) -> Reading? {
        guard let script = scripts[browser] ?? NSAppleScript(source: Self.source(for: browser)) else { return nil }
        scripts[browser] = script

        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        guard error == nil, result.numberOfItems >= 2 else { return nil } // denied, closed, timed out…
        return Reading(
            url: result.atIndex(1)?.stringValue,
            isPrivate: result.atIndex(2)?.stringValue == "incognito"
        )
    }

    /// Both scripts return `{url, mode}`. No windows gives an empty URL.
    private static func source(for browser: Browser) -> String {
        switch browser {
        case .safari:
            """
            with timeout of 2 seconds
                tell application id "com.apple.Safari"
                    if (count of windows) is 0 then return {"", ""}
                    return {URL of current tab of front window, ""}
                end tell
            end timeout
            """
        case .chrome:
            """
            with timeout of 2 seconds
                tell application id "com.google.Chrome"
                    if (count of windows) is 0 then return {"", ""}
                    return {URL of active tab of front window, mode of front window}
                end tell
            end timeout
            """
        }
    }
}
