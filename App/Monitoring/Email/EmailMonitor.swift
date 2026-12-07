import AppKit
import Detection

/// The email on screen, read through Accessibility.
struct EmailEvent: Sendable {
    let client: EmailClient
    let message: EmailMessage
    /// How long the read took, for `docs/` and the debug log.
    let readTime: Duration
}

/// Publishes an `EmailEvent` when the email on screen changes, in Mail.app or in
/// Gmail in Safari or Chrome.
///
/// Event-driven like `BrowserURLMonitor`: nothing runs unless it's enabled and a mail
/// app is in front. Window and content changes are debounced; reading is skipped when
/// the text didn't change. Never log email content outside debug builds.
@MainActor
final class EmailMonitor {
    let events: AsyncStream<EmailEvent>

    private let continuation: AsyncStream<EmailEvent>.Continuation
    private let extractor = ScreenTextExtractor()
    private var isEnabled = false
    private var current: (bundleID: String, pid: pid_t)?
    private var watcher: AccessibilityWatcher?
    private var debounceTask: Task<Void, Never>?
    private var lastDigest: Int?
    /// Retries left after a too-short read: a page tree Chrome just turned on fills in later.
    private var shortReadRetries = 0
    private static let maxShortReadRetries = 2
    private var activationObserver: NSObjectProtocol?

    /// Longer than the URL monitor's: emails render in steps, and reading the tree is pricier.
    private static let debounce: Duration = .milliseconds(700)
    /// Shorter than this, it's a list or a loading screen, not an email.
    static let minimumCharacters = 80

    init() {
        (events, continuation) = AsyncStream.makeStream(of: EmailEvent.self, bufferingPolicy: .bufferingNewest(4))
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.frontmostChanged(to: app) }
        }
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            frontmostChanged(to: NSWorkspace.shared.frontmostApplication)
        } else {
            detach()
        }
    }

    private static var watchedBundleIDs: Set<String> {
        Set(Browser.allCases.map(\.bundleID) + [EmailClient.mailBundleID])
    }

    private func frontmostChanged(to app: NSRunningApplication?) {
        guard isEnabled else { return }
        guard let app, let bundleID = app.bundleIdentifier, Self.watchedBundleIDs.contains(bundleID) else { return detach() }
        guard current?.pid != app.processIdentifier else { return }

        detach()
        current = (bundleID, app.processIdentifier)
        if bundleID == Browser.chrome.bundleID {
            let enabled = AXElementNode.enableWebAccessibility(pid: app.processIdentifier)
            Self.debug("Chrome page accessibility \(enabled ? "on" : "could not be turned on")")
        }
        watcher = AccessibilityWatcher(pid: app.processIdentifier, watchContent: bundleID == EmailClient.mailBundleID) { [weak self] in
            self?.scheduleRead()
        }
        scheduleRead()
    }

    private func detach() {
        debounceTask?.cancel()
        watcher?.stop()
        debounceTask = nil
        watcher = nil
        current = nil
        lastDigest = nil
    }

    private func scheduleRead(isRetry: Bool = false) {
        if !isRetry { shortReadRetries = Self.maxShortReadRetries }
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: isRetry ? .seconds(1) : Self.debounce)
            guard !Task.isCancelled else { return }
            self?.read()
        }
    }

    /// On the main actor: AX calls are synchronous IPC, bounded by the extractor's limits
    /// and a 0.5 s messaging timeout, and only run after a debounced change.
    private func read() {
        guard isEnabled, let target = current else { return }
        guard let window = AXElementNode.focusedWindow(pid: target.pid) else {
            Self.debug("no focused window (Accessibility denied, or the app has no windows)")
            return
        }
        let title = window.title
        guard let client = EmailClient.detect(bundleID: target.bundleID, windowTitle: title) else {
            Self.debug("not a mail window: \(target.bundleID) title=\(title.map { "\"\($0)\"" } ?? "nil")")
            return
        }

        let clock = ContinuousClock()
        let start = clock.now
        let screen = extractor.extract(from: window)
        let elapsed = clock.now - start

        guard screen.text.count >= Self.minimumCharacters else {
            Self.debug("\(client.displayName): only \(screen.text.count) chars read in \(elapsed), below \(Self.minimumCharacters)")
            if shortReadRetries > 0 {
                shortReadRetries -= 1
                scheduleRead(isRetry: true)
            }
            return
        }
        let digest = screen.text.hashValue
        guard digest != lastDigest else { return }
        lastDigest = digest

        let message = EmailMessageBuilder.message(from: screen, client: client, windowTitle: title)
        continuation.yield(EmailEvent(client: client, message: message, readTime: elapsed))
    }

    /// Why a read stopped early, in debug builds only. The title may name an email, so never in release.
    private static func debug(_ message: @autoclosure () -> String) {
        #if DEBUG
        print("[email]   \(message())")
        #endif
    }
}
