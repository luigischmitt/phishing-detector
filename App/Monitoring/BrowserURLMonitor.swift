import AppKit

/// Publishes a `BrowserURLEvent` each time the active tab of Safari or Chrome
/// moves to a new URL.
///
/// Nothing runs unless it is enabled *and* a watched browser is in front:
/// - an Accessibility observer reports window/title changes (debounced 300 ms);
/// - a 2 s safety read catches URL changes that keep the same title.
///
/// Never log URLs here outside debug builds.
@MainActor
final class BrowserURLMonitor {
    /// Single consumer.
    let events: AsyncStream<BrowserURLEvent>

    private let continuation: AsyncStream<BrowserURLEvent>.Continuation
    private let reader = BrowserURLReader()
    private var filter = URLChangeFilter()
    private var isEnabled = false
    private var current: (browser: Browser, pid: pid_t)?
    private var watcher: AccessibilityWatcher?
    private var debounceTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var activationObserver: NSObjectProtocol?

    private static let debounce: Duration = .milliseconds(300)
    private static let safetyInterval: Duration = .seconds(2)

    init() {
        (events, continuation) = AsyncStream.makeStream(of: BrowserURLEvent.self, bufferingPolicy: .bufferingNewest(16))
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

    // MARK: - Following the front app

    private func frontmostChanged(to app: NSRunningApplication?) {
        guard isEnabled else { return }
        guard let app, let bundleID = app.bundleIdentifier,
              let browser = Browser.allCases.first(where: { $0.bundleID == bundleID })
        else { return detach() }
        guard current?.pid != app.processIdentifier else { return }

        detach()
        current = (browser, app.processIdentifier)
        watcher = AccessibilityWatcher(pid: app.processIdentifier) { [weak self] in self?.scheduleCheck() }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: Self.safetyInterval)
            }
        }
    }

    private func detach() {
        debounceTask?.cancel()
        pollTask?.cancel()
        watcher?.stop()
        debounceTask = nil
        pollTask = nil
        watcher = nil
        current = nil
    }

    // MARK: - Reading

    private func scheduleCheck() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            await self?.check()
        }
    }

    private func check() async {
        guard let target = current else { return }
        let reading = await reader.read(target.browser)
        // The user may have switched away while AppleScript was running.
        guard isEnabled, current?.pid == target.pid, let reading,
              let url = URLNormalizer.normalize(reading.url),
              filter.accept(browser: target.browser, url: url)
        else { return }
        continuation.yield(BrowserURLEvent(browser: target.browser, url: url, isPrivate: reading.isPrivate))
    }
}
